// lib/features/courses/presentation/course_qa_sheet.dart
import 'package:flutter/material.dart';

import '../../../core/config/app_colors.dart';
import '../../../core/api/api_exception.dart';
import '../data/course_models.dart';
import '../data/course_repository.dart';
import 'course_widgets.dart';

/// Questions & answers for a course (or one lesson). Who may accept / answer
/// is decided by the server (`can_accept`, enrolment); others are shown only
/// as a first name and class.
Future<void> showCourseQaSheet(BuildContext context, {required CourseRepository repo, required int courseId, int? lessonId}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FractionallySizedBox(heightFactor: .9, child: _QaSheet(repo: repo, courseId: courseId, lessonId: lessonId)),
  );
}

class _QaSheet extends StatefulWidget {
  const _QaSheet({required this.repo, required this.courseId, this.lessonId});
  final CourseRepository repo;
  final int courseId;
  final int? lessonId;

  @override
  State<_QaSheet> createState() => _QaSheetState();
}

class _QaSheetState extends State<_QaSheet> {
  late Future<List<CourseQaThread>> _future;
  final _title = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _future = widget.repo.questions(widget.courseId, lessonId: widget.lessonId);

  Future<void> _act(Future<String> Function() fn) async {
    setState(() => _busy = true);
    try {
      final msg = await fn();
      if (mounted) courseSnack(context, msg);
      setState(_load);
    } on ApiException catch (e) {
      if (mounted) courseSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reply(CourseQaThread q) async {
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reply'),
        content: TextField(controller: ctrl, autofocus: true, maxLines: 4, maxLength: 4000),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Post')),
        ],
      ),
    );
    if (text != null && text.isNotEmpty) await _act(() => widget.repo.reply(q.id, text));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
          child: Row(children: [
            Expanded(child: Text(widget.lessonId != null ? 'Questions on this lesson' : 'Questions & answers', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _title,
                maxLength: 160,
                decoration: const InputDecoration(hintText: 'Ask the instructor or the class…', counterText: '', isDense: true),
              ),
            ),
            IconButton(
              tooltip: 'Ask',
              onPressed: _busy
                  ? null
                  : () {
                      final t = _title.text.trim();
                      if (t.isEmpty) return;
                      _title.clear();
                      _act(() => widget.repo.ask(widget.courseId, t, lessonId: widget.lessonId));
                    },
              icon: Icon(Icons.send_rounded, color: AppColors.primary),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('Others see your first name and class only.', style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
        ),
        const Divider(),
        Expanded(
          child: FutureBuilder<List<CourseQaThread>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              if (snap.hasError) return Center(child: Text(ApiException.from(snap.error!).message));
              final list = snap.data!;
              if (list.isEmpty) return const Center(child: Text('No questions yet. Be the first to ask.'));
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                itemCount: list.length,
                separatorBuilder: (_, __) => const Divider(height: 24),
                itemBuilder: (_, i) => _thread(list[i]),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _thread(CourseQaThread q) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(q.title, style: const TextStyle(fontWeight: FontWeight.w800))),
        CourseStatusPill(label: q.answered ? 'Answered' : 'Waiting', tone: q.answered ? 'is-green' : 'is-amber'),
      ]),
      Text('${q.mine ? 'You' : q.author}${q.ago != null ? ' · ${q.ago}' : ''}${widget.lessonId == null && q.lesson != null ? ' · ${q.lesson}' : ''}',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      if (q.body != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(q.body!)),
      for (final a in q.answers)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: a.accepted ? const Color(0xFFECFDF5) : (a.byInstructor ? const Color(0xFFEEF2FF) : const Color(0xFFF8FAFC)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${a.mine ? 'You' : a.author}${a.ago != null ? ' · ${a.ago}' : ''}${a.accepted ? ' · Best answer' : ''}',
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary, fontWeight: a.accepted ? FontWeight.w700 : null)),
            Text(a.body),
            if (q.canAccept && !a.accepted && !a.mine)
              TextButton.icon(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                onPressed: _busy ? null : () => _act(() => widget.repo.accept(q.id, a.id)),
                icon: const Icon(Icons.check, size: 16),
                label: const Text('This answered it'),
              ),
          ]),
        ),
      TextButton(onPressed: _busy ? null : () => _reply(q), child: const Text('Reply')),
    ]);
  }
}
