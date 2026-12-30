// lib/features/courses/presentation/courses_home_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_colors.dart';
import '../../../core/api/api_exception.dart';

import '../../../shared/widgets/api_error_widget.dart';
import '../data/course_models.dart';
import '../data/course_repository.dart';
import 'course_detail_screen.dart';
import 'course_providers.dart';
import 'course_widgets.dart';

/// Online Courses home for the child in the switcher: what they are studying
/// (with the same numbers the school sees), courses they can join, certificates
/// and "Have a code?". Pull to refresh.
class CoursesHomeScreen extends ConsumerStatefulWidget {
  const CoursesHomeScreen({super.key, this.repository, this.title = 'My Courses'});

  /// The staff app passes its own repository; the parent app uses the selected child's.
  final CourseRepository? repository;
  final String title;

  @override
  ConsumerState<CoursesHomeScreen> createState() => _CoursesHomeScreenState();
}

class _CoursesHomeScreenState extends ConsumerState<CoursesHomeScreen> {
  Future<CourseHome>? _future;
  CourseRepository? _repo;

  CourseRepository get repo => widget.repository ?? ref.read(courseRepositoryProvider);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final CourseRepository r = widget.repository ?? ref.watch(courseRepositoryProvider);
    if (_repo == null || _repo!.learnerKey != r.learnerKey) {
      _repo = r;
      _future = r.home();
      // Any learning time saved while offline goes up now.
      r.flushQueued();
    }
  }

  Future<void> _reload() async {
    setState(() => _future = repo.home());
    await _future;
  }

  void _open(int courseId) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CourseDetailScreen(courseId: courseId, repository: repo)));
    if (mounted) _reload();
  }

  Future<void> _redeem() async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Join with a code'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'Invite code', helperText: 'Your school or teacher gives this code.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Join')),
        ],
      ),
    );
    if (code == null || code.isEmpty) return;
    try {
      final (msg, courseId) = await repo.redeem(code);
      if (!mounted) return;
      courseSnack(context, msg);
      if (courseId != null) _open(courseId);
    } on ApiException catch (e) {
      if (mounted) courseSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text(widget.title),
          actions: [
            IconButton(tooltip: 'Join with a code', icon: const Icon(Icons.confirmation_number_outlined), onPressed: _redeem),
          ],
          bottom: const TabBar(tabs: [Tab(text: 'Learning'), Tab(text: 'Browse')]),
        ),
        body: FutureBuilder<CourseHome>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) return ApiErrorWidget(error: snap.error!, onRetry: _reload);
            final h = snap.data!;
            return TabBarView(children: [
              RefreshIndicator(onRefresh: _reload, child: _learning(h)),
              RefreshIndicator(onRefresh: _reload, child: _browse(h)),
            ]);
          },
        ),
      ),
    );
  }

  Widget _learning(CourseHome h) {
    final mine = [...h.inProgress, ...h.completed, ...h.expired];
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (h.continueCard != null) _continue(h.continueCard!),
      _weekCard(h),
      const SizedBox(height: 12),
      if (mine.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 24),
          child: CourseEmpty(title: 'No courses yet', message: 'Courses the school gives, and the ones you join, appear here.', icon: Icons.school_outlined),
        ),
      for (final c in mine) _CourseTile(card: c, onTap: () => _open(c.id)),
      if (h.certificates.isNotEmpty) ...[
        const SizedBox(height: 8),
        const Text('Certificates', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 6),
        for (final cert in h.certificates)
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: AppColors.border)),
            child: ListTile(
              leading: const Icon(Icons.workspace_premium_outlined, color: Color(0xFFB45309)),
              title: Text(cert.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('No. ${cert.no}${cert.issuedOn != null ? ' · ${cert.issuedOn}' : ''}'),
              trailing: const Icon(Icons.picture_as_pdf_outlined),
              onTap: () => openCoursePdf(context, 'Certificate', 'certificate-${cert.no}.pdf', () => repo.certificatePdf(cert.courseId)),
            ),
          ),
        TextButton.icon(
          onPressed: () => openCoursePdf(context, 'Learning transcript', 'transcript.pdf', repo.transcriptPdf),
          icon: const Icon(Icons.summarize_outlined),
          label: const Text('Full transcript (all courses)'),
        ),
      ],
    ]);
  }

  Widget _browse(CourseHome h) {
    if (h.browse.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: const [
        SizedBox(height: 24),
        CourseEmpty(title: 'Nothing new to join', message: 'Training and CPD courses the school opens for staff appear here.', icon: Icons.travel_explore_outlined),
      ]);
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      for (final c in h.browse) _CourseTile(card: c, onTap: () => _open(c.id)),
    ]);
  }

  Widget _continue(CourseCard c) {
    final s = c.summary!;
    return Card(
      elevation: 0,
      color: const Color(0xFFEEF2FF),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _open(c.id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            CourseProgressRing(pct: s.pct),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('CONTINUE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .6, color: Color(0xFF475569))),
                Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                Text('${s.done} of ${s.total} lessons · ${s.time}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
              ]),
            ),
            Icon(Icons.play_circle_fill, size: 36, color: AppColors.primary),
          ]),
        ),
      ),
    );
  }

  Widget _weekCard(CourseHome h) {
    final max = h.week.fold<int>(1, (m, d) => d.minutes > m ? d.minutes : m);
    final total = h.week.fold<int>(0, (n, d) => n + d.minutes);
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: AppColors.border)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('$total min this week', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
            const Icon(Icons.local_fire_department, color: Color(0xFFF59E0B), size: 18),
            Text(' ${h.streak}-day streak', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
          ]),
          Text('${h.totalTime} learned in all', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          const SizedBox(height: 10),
          SizedBox(
            height: 64,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < h.week.length; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Container(
                        height: 4 + 40 * h.week[i].minutes / max,
                        decoration: BoxDecoration(
                          color: i == h.week.length - 1 ? AppColors.primary : AppColors.primary.withValues(alpha: .35),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(h.week[i].day.substring(0, h.week[i].day.length >= 2 ? 2 : h.week[i].day.length), style: const TextStyle(fontSize: 10.5)),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Deep link `/dashboard/courses/:id` (the Today card): the course page for the
/// child in the switcher.
class CourseDetailRoute extends ConsumerWidget {
  const CourseDetailRoute({super.key, required this.courseId});
  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      CourseDetailScreen(courseId: courseId, repository: ref.watch(courseRepositoryProvider));
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({required this.card, required this.onTap});
  final CourseCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = card.summary;
    final due = s != null ? courseDueLine(s) : null;
    final late = s != null && (s.dueDays ?? 1) < 0 && !s.isCompleted;
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: AppColors.border)),
      child: InkWell(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(children: [
            CourseCover(url: card.coverUrl, height: 110),
            if (s != null) Positioned(left: 10, top: 10, child: CourseStatusPill(label: s.statusLabel, tone: s.statusTone)),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(card.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 4),
              Wrap(spacing: 10, runSpacing: 2, children: [
                if (card.instructors.isNotEmpty) _meta(Icons.person_outline, card.instructors.first),
                _meta(Icons.play_circle_outline, '${card.lessons} lessons'),
                if (card.ratingAvg != null) _meta(Icons.star_rounded, '${card.ratingAvg} (${card.ratingCount})', color: const Color(0xFFF59E0B)),
                if (card.cpdHours != null) _meta(Icons.workspace_premium_outlined, '${_h(card.cpdHours!)} CPD h'),
              ]),
              const SizedBox(height: 8),
              if (s != null) ...[
                CourseProgressBar(pct: s.pct),
                const SizedBox(height: 4),
                Text('${s.done} of ${s.total} lessons · ${s.time}${s.lastActive != null ? ' · last studied ${s.lastActive}' : ''}',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                if (due != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(due, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: late ? AppColors.error : (s.isCompleted ? AppColors.success : const Color(0xFFB45309)))),
                  ),
              ] else
                Row(children: [
                  if (card.isFree)
                    const Text('Free', style: TextStyle(fontWeight: FontWeight.w800))
                  else ...[
                    Text(card.price ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (card.compareAt != null) ...[
                      const SizedBox(width: 6),
                      Text(card.compareAt!, style: TextStyle(decoration: TextDecoration.lineThrough, color: AppColors.textSecondary)),
                    ],
                  ],
                  const Spacer(),
                  const Text('View', style: TextStyle(fontWeight: FontWeight.w700)),
                  const Icon(Icons.chevron_right),
                ]),
            ]),
          ),
        ]),
      ),
    );
  }

  static String _h(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  Widget _meta(IconData icon, String text, {Color? color}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: color ?? AppColors.textSecondary),
        const SizedBox(width: 3),
        Text(text, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      ]);
}
