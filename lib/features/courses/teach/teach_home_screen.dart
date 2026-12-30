// lib/features/courses/teach/teach_home_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/config/app_colors.dart';
import '../../../shared/widgets/api_error_widget.dart';
import '../presentation/course_providers.dart';
import '../presentation/course_widgets.dart';
import 'marking_screen.dart';
import 'teach_course_screen.dart';
import 'teach_repository.dart';

/// "Teach courses": the courses this login runs, with what needs them first —
/// learners at risk / overdue, work to mark, questions waiting. The builder
/// itself stays on the web (plan §10).
class TeachHomeScreen extends ConsumerStatefulWidget {
  const TeachHomeScreen({super.key});

  @override
  ConsumerState<TeachHomeScreen> createState() => _TeachHomeScreenState();
}

class _TeachHomeScreenState extends ConsumerState<TeachHomeScreen> {
  late Future<({List<Map<String, dynamic>> courses, Map<String, dynamic> totals})> _future;

  TeachRepository get repo => ref.read(teachRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _future = repo.courses();
  }

  Future<void> _reload() async {
    setState(() => _future = repo.courses());
    await _future;
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Teach courses')),
      body: FutureBuilder(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return ApiErrorWidget(error: snap.error!, onRetry: _reload);
          final courses = snap.data!.courses;
          final t = snap.data!.totals;
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Row(children: [
                _stat('Learners', '${t['learners'] ?? 0}', Icons.groups_outlined, AppColors.info, null),
                _stat('At risk', '${t['at_risk'] ?? 0}', Icons.warning_amber_rounded, AppColors.error, () => _push(AtRiskScreen(repo: repo))),
              ]),
              Row(children: [
                _stat('To mark', '${t['to_mark'] ?? 0}', Icons.rate_review_outlined, AppColors.warning, () => _push(MarkingScreen(repo: repo))),
                _stat('Questions', '${t['questions'] ?? 0}', Icons.forum_outlined, const Color(0xFF6366F1), null),
              ]),
              const SizedBox(height: 8),
              if (courses.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 32),
                  child: CourseEmpty(title: 'No courses yet', message: 'Courses you build or teach on the web appear here.', icon: Icons.cast_for_education_outlined),
                ),
              for (final c in courses) _course(c),
            ]),
          );
        },
      ),
    );
  }

  Widget _stat(String label, String value, IconData icon, Color color, VoidCallback? onTap) => Expanded(
        child: Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.border)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                CircleAvatar(radius: 18, backgroundColor: color.withValues(alpha: .12), child: Icon(icon, color: color, size: 20)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                    Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  ]),
                ),
                if (onTap != null) const Icon(Icons.chevron_right, color: AppColors.textHint),
              ]),
            ),
          ),
        ),
      );

  Widget _course(Map<String, dynamic> c) {
    final rating = c['rating'] is Map ? c['rating'] as Map : null;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(top: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.border)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _push(TeachCourseScreen(repo: repo, courseId: (c['id'] as num).toInt(), title: '${c['title']}')),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('${c['title']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
              CourseStatusPill(label: '${c['status_label']}', tone: c['status'] == 'published' ? 'is-green' : 'is-gray'),
            ]),
            const SizedBox(height: 6),
            CourseProgressBar(pct: (c['avg_progress'] as num?)?.toDouble() ?? 0),
            const SizedBox(height: 6),
            Wrap(spacing: 12, runSpacing: 4, children: [
              _meta(Icons.groups_outlined, '${c['learners']} learners'),
              _meta(Icons.flag_outlined, '${c['completion_pct']} % completed'),
              if ((c['at_risk'] as num? ?? 0) > 0) _meta(Icons.warning_amber_rounded, '${c['at_risk']} at risk', color: AppColors.error),
              if ((c['to_mark'] as num? ?? 0) > 0) _meta(Icons.rate_review_outlined, '${c['to_mark']} to mark', color: const Color(0xFFB45309)),
              if ((c['questions_open'] as num? ?? 0) > 0) _meta(Icons.forum_outlined, '${c['questions_open']} questions', color: const Color(0xFF4338CA)),
              if (rating != null) _meta(Icons.star_rounded, '${rating['avg']} (${rating['count']})', color: const Color(0xFFF59E0B)),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _meta(IconData i, String t, {Color? color}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(i, size: 15, color: color ?? AppColors.textSecondary),
        const SizedBox(width: 3),
        Text(t, style: TextStyle(fontSize: 12.5, color: color ?? AppColors.textSecondary, fontWeight: color != null ? FontWeight.w700 : null)),
      ]);
}

/// One learner row (the Register's numbers, formatted by the server).
class TeachLearnerTile extends StatelessWidget {
  const TeachLearnerTile({super.key, required this.row, this.showCourse = false, this.selected, this.onSelect});
  final Map<String, dynamic> row;
  final bool showCourse;
  final bool? selected;
  final ValueChanged<bool?>? onSelect;

  @override
  Widget build(BuildContext context) {
    final pct = (row['progress_pct'] as num?)?.toDouble() ?? 0;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.border)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 12, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (onSelect != null) Checkbox(value: selected ?? false, onChanged: onSelect) else const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('${row['learner']}', style: const TextStyle(fontWeight: FontWeight.w700))),
                CourseStatusPill(label: '${row['status_label']}', tone: '${row['status_tone']}'),
              ]),
              if (showCourse && row['course'] != null) Text('${row['course']}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const SizedBox(height: 4),
              CourseProgressBar(pct: pct),
              Text(
                [
                  'Lessons ${row['lessons']}',
                  '${row['time']}',
                  if (row['last_active'] != null) 'last active ${row['last_active']}' else 'not started',
                  if (row['due'] != null) 'due ${row['due']}',
                ].join(' · '),
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              if (row['reason'] != null) Text('${row['reason']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// At risk / overdue / inactive / behind across my courses, with "Remind".
class AtRiskScreen extends StatefulWidget {
  const AtRiskScreen({super.key, required this.repo});
  final TeachRepository repo;

  @override
  State<AtRiskScreen> createState() => _AtRiskScreenState();
}

class _AtRiskScreenState extends State<AtRiskScreen> {
  late Future<List<Map<String, dynamic>>> _future = widget.repo.atRisk();
  final Set<int> _picked = {};
  bool _busy = false;

  Future<void> _remind() async {
    setState(() => _busy = true);
    try {
      final msg = await widget.repo.remind(_picked.toList());
      if (mounted) courseSnack(context, msg);
      setState(() {
        _picked.clear();
        _future = widget.repo.atRisk();
      });
    } on ApiException catch (e) {
      if (mounted) courseSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Learners who need a nudge')),
      floatingActionButton: _picked.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _remind,
              icon: const Icon(Icons.notifications_active_outlined),
              label: Text('Remind ${_picked.length}'),
            ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return ApiErrorWidget(error: snap.error!, onRetry: () => setState(() => _future = widget.repo.atRisk()));
          final rows = snap.data!;
          if (rows.isEmpty) {
            return const Center(child: CourseEmpty(title: 'Nobody needs a nudge', message: 'Learners who are overdue, at risk, inactive or behind appear here.', icon: Icons.sentiment_satisfied_alt));
          }
          return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text('A reminder goes to the learner (for a student: the parents) as a bell + push, at most once a day each.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ),
            for (final r in rows)
              TeachLearnerTile(
                row: r,
                showCourse: true,
                selected: _picked.contains((r['enrollment_id'] as num).toInt()),
                onSelect: (v) => setState(() {
                  final id = (r['enrollment_id'] as num).toInt();
                  v == true ? _picked.add(id) : _picked.remove(id);
                }),
              ),
          ]);
        },
      ),
    );
  }
}
