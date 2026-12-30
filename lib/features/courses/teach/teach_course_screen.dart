// lib/features/courses/teach/teach_course_screen.dart
import 'package:flutter/material.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/config/app_colors.dart';
import '../../../shared/widgets/api_error_widget.dart';
import '../presentation/course_widgets.dart';
import 'teach_home_screen.dart';
import 'teach_repository.dart';

/// One course I teach: its learners (filterable by status), questions to
/// answer, announcements to post and the learners' ratings.
class TeachCourseScreen extends StatelessWidget {
  const TeachCourseScreen({super.key, required this.repo, required this.courseId, required this.title});
  final TeachRepository repo;
  final int courseId;
  final String title;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          bottom: const TabBar(isScrollable: true, tabs: [Tab(text: 'Learners'), Tab(text: 'Q&A'), Tab(text: 'Announcements'), Tab(text: 'Ratings')]),
        ),
        body: TabBarView(children: [
          _Learners(repo: repo, courseId: courseId),
          _Questions(repo: repo, courseId: courseId),
          _Announcements(repo: repo, courseId: courseId),
          _Reviews(repo: repo, courseId: courseId),
        ]),
      ),
    );
  }
}

Future<void> _act(BuildContext context, Future<String> Function() fn, VoidCallback reload) async {
  try {
    final msg = await fn();
    if (context.mounted) courseSnack(context, msg);
    reload();
  } on ApiException catch (e) {
    if (context.mounted) courseSnack(context, e.message, error: true);
  }
}

Future<String?> _textDialog(BuildContext context, String title, {String initial = '', String action = 'Post', int maxLength = 4000}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctrl, autofocus: true, maxLines: 5, maxLength: maxLength),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(action)),
      ],
    ),
  );
}

class _Learners extends StatefulWidget {
  const _Learners({required this.repo, required this.courseId});
  final TeachRepository repo;
  final int courseId;

  @override
  State<_Learners> createState() => _LearnersState();
}

class _LearnersState extends State<_Learners> {
  static const _filters = {'': 'All', 'attention': 'Need a nudge', 'not_started': 'Not started', 'completed': 'Completed'};
  String _status = '';
  late Future<List<Map<String, dynamic>>> _future = widget.repo.learners(widget.courseId);

  void _load() => setState(() => _future = widget.repo.learners(widget.courseId, status: _status));

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      SizedBox(
        height: 52,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), children: [
          for (final f in _filters.entries)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(label: Text(f.value), selected: _status == f.key, onSelected: (_) {
                _status = f.key;
                _load();
              }),
            ),
        ]),
      ),
      Expanded(
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) return ApiErrorWidget(error: snap.error!, onRetry: _load);
            final rows = snap.data!;
            if (rows.isEmpty) return const Center(child: Text('No learners here.'));
            return RefreshIndicator(
              onRefresh: () async => _load(),
              child: ListView(padding: const EdgeInsets.all(12), children: [for (final r in rows) TeachLearnerTile(row: r)]),
            );
          },
        ),
      ),
    ]);
  }
}

class _Questions extends StatefulWidget {
  const _Questions({required this.repo, required this.courseId});
  final TeachRepository repo;
  final int courseId;

  @override
  State<_Questions> createState() => _QuestionsState();
}

class _QuestionsState extends State<_Questions> {
  String _filter = 'open';
  late Future<List<Map<String, dynamic>>> _future = widget.repo.questions(widget.courseId);

  void _load() => setState(() => _future = widget.repo.questions(widget.courseId, filter: _filter));

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'open', label: Text('Waiting')), ButtonSegment(value: 'answered', label: Text('Answered')), ButtonSegment(value: 'all', label: Text('All'))],
          selected: {_filter},
          onSelectionChanged: (s) {
            _filter = s.first;
            _load();
          },
        ),
      ),
      Expanded(
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) return ApiErrorWidget(error: snap.error!, onRetry: _load);
            final rows = snap.data!;
            if (rows.isEmpty) return Center(child: Text(_filter == 'open' ? 'No questions waiting.' : 'No questions here.'));
            return ListView(padding: const EdgeInsets.all(12), children: [for (final q in rows) _thread(q)]);
          },
        ),
      ),
    ]);
  }

  Widget _thread(Map<String, dynamic> q) {
    final id = (q['id'] as num).toInt();
    final answers = (q['answers'] as List? ?? const []).whereType<Map>().toList();
    final answered = q['status'] == 'answered';
    final hidden = q['hidden'] == true;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: hidden ? const Color(0xFFF1F5F9) : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.border)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${q['title']}', style: const TextStyle(fontWeight: FontWeight.w800))),
            CourseStatusPill(label: answered ? 'Answered' : 'Waiting', tone: answered ? 'is-green' : 'is-amber'),
          ]),
          Text('${q['author']} · ${q['asked_ago'] ?? ''}${q['lesson'] != null ? ' · ${q['lesson']}' : ''}${hidden ? ' · hidden' : ''}',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          if (q['body'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${q['body']}')),
          for (final a in answers)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: a['accepted'] == true ? const Color(0xFFECFDF5) : (a['by_instructor'] == true ? const Color(0xFFEEF2FF) : const Color(0xFFF8FAFC)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${a['author']} · ${a['ago'] ?? ''}${a['accepted'] == true ? ' · best answer' : ''}', style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                Text('${a['body']}'),
                if (a['accepted'] != true && a['by_instructor'] != true)
                  TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                    onPressed: () => _act(context, () => widget.repo.qaAct(id, 'accept', answerId: (a['id'] as num).toInt()), _load),
                    child: const Text('Mark as the answer'),
                  ),
              ]),
            ),
          Row(children: [
            TextButton.icon(
              onPressed: () async {
                final t = await _textDialog(context, 'Answer');
                if (t != null && t.isNotEmpty && mounted) await _act(this.context, () => widget.repo.answer(id, t), _load);
              },
              icon: const Icon(Icons.reply, size: 18),
              label: const Text('Answer'),
            ),
            const Spacer(),
            IconButton(
              tooltip: answered ? 'Reopen' : 'Mark answered',
              onPressed: () => _act(context, () => widget.repo.qaAct(id, answered ? 'reopen' : 'accept'), _load),
              icon: Icon(answered ? Icons.undo : Icons.check),
            ),
            IconButton(
              tooltip: hidden ? 'Show to learners' : 'Hide from learners',
              onPressed: () => _act(context, () => widget.repo.qaAct(id, hidden ? 'show' : 'hide'), _load),
              icon: Icon(hidden ? Icons.visibility : Icons.visibility_off_outlined),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _Announcements extends StatefulWidget {
  const _Announcements({required this.repo, required this.courseId});
  final TeachRepository repo;
  final int courseId;

  @override
  State<_Announcements> createState() => _AnnouncementsState();
}

class _AnnouncementsState extends State<_Announcements> {
  late Future<({List<Map<String, dynamic>> items, bool pushOn})> _future = widget.repo.announcements(widget.courseId);
  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _busy = false;

  void _load() => setState(() => _future = widget.repo.announcements(widget.courseId));

  Future<void> _post() async {
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      courseSnack(context, 'Write a title and a message.', error: true);
      return;
    }
    setState(() => _busy = true);
    await _act(context, () => widget.repo.announce(widget.courseId, _title.text.trim(), _body.text.trim()), () {
      _title.clear();
      _body.clear();
      _load();
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return ApiErrorWidget(error: snap.error!, onRetry: _load);
        final d = snap.data!;
        return ListView(padding: const EdgeInsets.all(12), children: [
          TextField(controller: _title, maxLength: 160, decoration: const InputDecoration(labelText: 'Title', counterText: '')),
          const SizedBox(height: 6),
          TextField(controller: _body, maxLines: 4, maxLength: 5000, decoration: const InputDecoration(labelText: 'Message to everyone in this course')),
          FilledButton.icon(onPressed: _busy ? null : _post, icon: const Icon(Icons.send), label: const Text('Post')),
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 12),
            child: Text(
              d.pushOn ? 'Shows on the course page; learners (and parents) also get a bell + push.' : 'Shows on the course page. The school has push for announcements switched off.',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
          for (final a in d.items)
            Card(
              elevation: 0,
              color: const Color(0xFFFFFBEB),
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text('${a['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${a['body']}\n${a['date'] ?? ''}${(a['recipients'] as num? ?? 0) > 0 ? ' · sent to ${a['recipients']}' : ''}'),
                isThreeLine: true,
                trailing: IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _act(context, () => widget.repo.deleteAnnouncement((a['id'] as num).toInt()), _load),
                ),
              ),
            ),
        ]);
      },
    );
  }
}

class _Reviews extends StatefulWidget {
  const _Reviews({required this.repo, required this.courseId});
  final TeachRepository repo;
  final int courseId;

  @override
  State<_Reviews> createState() => _ReviewsState();
}

class _ReviewsState extends State<_Reviews> {
  late Future<({Map<String, dynamic> summary, List<Map<String, dynamic>> reviews})> _future = widget.repo.reviews(widget.courseId);

  void _load() => setState(() => _future = widget.repo.reviews(widget.courseId));

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return ApiErrorWidget(error: snap.error!, onRetry: _load);
        final s = snap.data!.summary;
        final rows = snap.data!.reviews;
        return ListView(padding: const EdgeInsets.all(12), children: [
          if (s['avg'] != null)
            Text('${s['avg']} ★ · ${s['count']} ${s['count'] == 1 ? 'rating' : 'ratings'}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18))
          else
            const Text('No ratings yet. Learners can rate once they are 30 % through.'),
          const SizedBox(height: 8),
          for (final r in rows)
            Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.border)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${'★' * ((r['rating'] as num?)?.toInt() ?? 0)} · ${r['author']}${r['hidden'] == true ? ' · hidden' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (r['body'] != null) Text('${r['body']}'),
                  if (r['reply'] != null) Text('Your reply: ${r['reply']}', style: const TextStyle(color: AppColors.textSecondary)),
                  TextButton(
                    onPressed: () async {
                      final t = await _textDialog(context, 'Reply', initial: '${r['reply'] ?? ''}', action: 'Save', maxLength: 2000);
                      if (t != null && context.mounted) await _act(context, () => widget.repo.replyReview((r['id'] as num).toInt(), t.isEmpty ? null : t), _load);
                    },
                    child: Text(r['reply'] == null ? 'Reply' : 'Edit reply'),
                  ),
                ]),
              ),
            ),
        ]);
      },
    );
  }
}
