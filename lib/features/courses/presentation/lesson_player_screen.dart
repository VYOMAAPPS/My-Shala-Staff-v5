// lib/features/courses/presentation/lesson_player_screen.dart
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart' show MultipartFile;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/config/app_colors.dart';
import '../../../core/api/api_exception.dart';
import '../../../shared/widgets/api_error_widget.dart';
import '../data/course_models.dart';
import '../data/course_repository.dart';
import 'course_qa_sheet.dart';
import 'course_quiz_screen.dart';
import 'course_tracker.dart';
import 'course_widgets.dart';

/// One lesson. Content comes from the server (video / audio through the signed
/// player page, notes as HTML, PDFs through a signed link, quizzes, hand-ins);
/// time is counted by [CourseTracker] under the same honest-time rules as the
/// web player, and saved on the phone when there is no connection.
class LessonPlayerScreen extends StatefulWidget {
  const LessonPlayerScreen({super.key, required this.repository, required this.courseId, required this.lessonId, required this.courseTitle});
  final CourseRepository repository;
  final int courseId;
  final int lessonId;
  final String courseTitle;

  @override
  State<LessonPlayerScreen> createState() => _LessonPlayerScreenState();
}

class _LessonPlayerScreenState extends State<LessonPlayerScreen> with WidgetsBindingObserver {
  CourseLessonOpen? _l;
  Object? _error;
  CourseTracker? _tracker;
  WebViewController? _web;
  Timer? _ui;
  final _scroll = ScrollController();
  bool _done = false;
  bool _takenOver = false;
  bool _busy = false;
  int _waiting = 0;
  double _coverage = 0;
  String? _lockedReason;

  CourseRepository get repo => widget.repository;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ui?.cancel();
    _tracker?.dispose(); // hands in the last beat
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final on = state == AppLifecycleState.resumed;
    _tracker?.setForeground(on);
    if (!on) _web?.runJavaScript('window.CP && CP.pause()').catchError((_) {});
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _l = null;
    });
    try {
      final l = await repo.openLesson(widget.courseId, widget.lessonId);
      if (!mounted) return;
      _done = l.isDone;
      _coverage = l.coverage;
      if (l.tracked && l.token != null) {
        _tracker = CourseTracker(
          repo: repo,
          courseId: widget.courseId,
          lessonId: widget.lessonId,
          token: l.token!,
          isMedia: l.isMedia,
          initialActiveSeconds: l.activeSeconds,
          onBeat: _onBeat,
          onTakenOver: () {
            if (mounted) setState(() => _takenOver = true);
          },
          onLocked: (r) {
            if (mounted) setState(() => _lockedReason = r);
          },
          onOffline: (n) {
            if (mounted) setState(() => _waiting = n);
          },
        )..start();
        _ui = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted && l.needsMarkComplete && !_done) setState(() {});
        });
      }
      if (l.isMedia && l.playerUrl != null) _web = _mediaController(l);
      if (l.type == 'embed' && l.payload['url'] != null) {
        _web = WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..loadRequest(Uri.parse('${l.payload['url']}'));
      }
      setState(() => _l = l);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  WebViewController _mediaController(CourseLessonOpen l) {
    final resume = l.position > 3 && !l.isDone ? l.position : 0;
    final q = '&start=$resume${l.noSkip ? '&max=${l.maxPosition}' : ''}';
    return WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel('CoursePlayer', onMessageReceived: (m) {
        try {
          final msg = jsonDecode(m.message);
          if (msg is Map && msg['type'] == 'tick') {
            double n(dynamic v) => v is num ? v.toDouble() : 0;
            _tracker?.mediaTick(n(msg['t']), n(msg['d']), msg['rate'] is num ? n(msg['rate']) : 1, msg['playing'] == true);
          }
        } catch (_) {}
      })
      ..loadRequest(Uri.parse('${l.playerUrl}$q'));
  }

  void _onBeat(Map<String, dynamic> r) {
    if (!mounted) return;
    setState(() {
      if (r['coverage'] is num) _coverage = (r['coverage'] as num).toDouble();
      _waiting = 0;
    });
    if (r['completed_now'] == true && !_done) {
      setState(() => _done = true);
      courseSnack(context, 'Lesson complete.');
      if (r['course_completed'] == true) _courseDone();
    }
  }

  void _onScroll() {
    _tracker?.interact();
    if (!_scroll.hasClients || _scroll.position.maxScrollExtent <= 0) return;
    final pct = (_scroll.offset / _scroll.position.maxScrollExtent * 100).clamp(0, 100).round();
    if (_tracker != null && pct > _tracker!.scroll) _tracker!.scroll = pct;
  }

  Future<void> _complete() async {
    final t = _tracker;
    if (t == null) return;
    setState(() => _busy = true);
    try {
      await t.send(); // the server needs the latest seconds first
      final r = await repo.complete(widget.courseId, widget.lessonId, t.token);
      if (!mounted) return;
      setState(() => _done = true);
      courseSnack(context, 'Lesson complete.');
      if (r['course_completed'] == true) _courseDone();
    } on ApiException catch (e) {
      if (mounted) courseSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _courseDone() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.emoji_events_outlined, size: 40, color: Color(0xFFF59E0B)),
        title: const Text('Course complete!'),
        content: const Text('Well done. If the course gives a certificate it appears on the course page.'),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Great'))],
      ),
    );
  }

  void _go(int lessonId) {
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => LessonPlayerScreen(repository: repo, courseId: widget.courseId, lessonId: lessonId, courseTitle: widget.courseTitle),
    ));
  }

  // ── UI ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l = _l;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l?.title ?? 'Lesson', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (l != null && l.tracked)
            IconButton(
              tooltip: 'Questions on this lesson',
              icon: const Icon(Icons.forum_outlined),
              onPressed: () => showCourseQaSheet(context, repo: repo, courseId: widget.courseId, lessonId: widget.lessonId),
            ),
        ],
      ),
      body: _error != null
          ? ApiErrorWidget(error: _error!, onRetry: _load)
          : l == null
              ? const Center(child: CircularProgressIndicator())
              : Listener(
                  onPointerDown: (_) => _tracker?.interact(),
                  onPointerMove: (_) => _tracker?.interact(),
                  child: Column(children: [
                    if (_takenOver) _banner('This course is open on another device, so time here is not counted.', 'Learn here', () async {
                      await _tracker?.claim();
                      if (mounted) setState(() => _takenOver = false);
                    }),
                    if (_lockedReason != null) _banner(_lockedReason!, null, null),
                    if (!l.tracked) _banner('Free preview — nothing is recorded. Enrol to track progress.', null, null),
                    if (_waiting > 0) _offline(),
                    Expanded(child: _content(l)),
                    _footer(l),
                  ]),
                ),
    );
  }

  Widget _content(CourseLessonOpen l) {
    switch (l.type) {
      case 'video':
      case 'audio':
        return ListView(children: [
          if (_web != null)
            AspectRatio(aspectRatio: l.type == 'audio' ? 16 / 7 : 16 / 9, child: WebViewWidget(controller: _web!))
          else
            const Padding(padding: EdgeInsets.all(24), child: Text('This media is not added yet.')),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (l.tracked) ...[
                Text(_done ? 'Completed' : 'Watched ${_coverage.round()} % — complete at ${l.threshold?.round() ?? 90} %',
                    style: TextStyle(fontWeight: FontWeight.w700, color: _done ? AppColors.success : AppColors.textPrimary)),
                const SizedBox(height: 6),
                CourseProgressBar(pct: _done ? 100 : _coverage),
                const SizedBox(height: 6),
                Text(l.noSkip ? 'Skipping ahead is switched off for this lesson.' : 'Only what you really play counts — skipping ahead does not.',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              ],
              ..._resources(l),
            ]),
          ),
        ]);
      case 'document':
        return Column(children: [
          Expanded(
            child: l.mediaUrl == null
                ? const Center(child: Text('The document is not added yet.'))
                : SfPdfViewer.network(l.mediaUrl!, onPageChanged: (_) => _tracker?.interact()),
          ),
          if (l.resources.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Column(children: _resources(l))),
        ]);
      case 'embed':
        return _web == null ? const Center(child: Text('This activity is not available.')) : WebViewWidget(controller: _web!);
      case 'live':
        return ListView(padding: const EdgeInsets.all(16), children: [
          const Icon(Icons.videocam_outlined, size: 48, color: Color(0xFF6366F1)),
          const SizedBox(height: 8),
          Text('${l.payload['title'] ?? 'Live session'}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          if (l.payload['when'] != null)
            Text('${l.payload['when']} · ${l.payload['minutes'] ?? ''} min${l.payload['teacher'] != null ? ' · ${l.payload['teacher']}' : ''}', textAlign: TextAlign.center),
          if (l.payload['description'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${l.payload['description']}')),
          const SizedBox(height: 12),
          Text('Join from Live Classes. Joining marks this lesson done where the school records attendance; otherwise press Mark complete once the session has started.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
          if (l.payload['recording'] != null)
            TextButton.icon(
              onPressed: () => launchUrl(Uri.parse('${l.payload['recording']}'), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.ondemand_video_outlined),
              label: const Text('Watch the recording'),
            ),
        ]);
      case 'quiz':
        return _quiz(l);
      case 'assignment':
        return _assignment(l);
      default:
        return SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            HtmlWidget('${l.payload['html'] ?? ''}'),
            ..._resources(l),
          ]),
        );
    }
  }

  List<Widget> _resources(CourseLessonOpen l) {
    if (l.resources.isEmpty) return const [];
    return [
      const SizedBox(height: 12),
      const Text('Files for this lesson', style: TextStyle(fontWeight: FontWeight.w800)),
      for (final r in l.resources)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.attach_file),
          title: Text(r.name),
          subtitle: Text('${(r.size / 1024).ceil()} KB'),
          trailing: const Icon(Icons.download_outlined),
          onTap: () => r.name.toLowerCase().endsWith('.pdf')
              ? openCoursePdf(context, r.name, r.name, () => repo.signedBytes(r.url))
              : launchUrl(Uri.parse(r.url), mode: LaunchMode.externalApplication),
        ),
    ];
  }

  // ── Quiz ───────────────────────────────────────────────────────────────

  Widget _quiz(CourseLessonOpen l) {
    final q = l.quiz ?? const {};
    final attempts = (q['attempts'] as List? ?? const []).whereType<Map>().toList();
    final open = q['open_attempt'];
    final limit = q['time_limit_s'] is num ? (q['time_limit_s'] as num).toInt() : null;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(q['kind'] == 'final' ? 'Final exam' : 'Quiz', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      const SizedBox(height: 4),
      Text([
        '${q['questions'] ?? 0} questions',
        'pass mark ${q['pass_pct'] ?? 0} %',
        if (limit != null) '${(limit / 60).ceil()} min',
        if (q['max_attempts'] != null) '${q['max_attempts']} attempts',
      ].join(' · ')),
      const SizedBox(height: 16),
      if (open != null || q['can_start'] == true)
        FilledButton.icon(
          onPressed: _busy ? null : () => _startQuiz(l),
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(open != null ? 'Continue the attempt' : (attempts.isEmpty ? 'Start' : 'Try again')),
        )
      else if (q['why_not'] != null)
        Text('${q['why_not']}', style: TextStyle(color: AppColors.textSecondary)),
      if (attempts.isNotEmpty) ...[
        const SizedBox(height: 16),
        const Text('Your attempts', style: TextStyle(fontWeight: FontWeight.w800)),
        for (final a in attempts)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Attempt ${a['attempt_no']}'),
            subtitle: Text(a['status'] == 'pending_review'
                ? 'Being marked by your instructor'
                : (a['status'] == 'in_progress' ? 'In progress' : '${a['percentage'] ?? 0} % · ${a['passed'] == true ? 'passed' : 'not passed'}')),
            trailing: a['status'] == 'graded' || a['status'] == 'pending_review' ? const Icon(Icons.chevron_right) : null,
            onTap: a['status'] == 'graded' || a['status'] == 'pending_review'
                ? () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => CourseQuizResultScreen(repository: repo, courseId: widget.courseId, attemptId: (a['id'] as num).toInt())))
                : null,
          ),
      ],
    ]);
  }

  Future<void> _startQuiz(CourseLessonOpen l) async {
    setState(() => _busy = true);
    try {
      final attempt = await repo.startQuiz(widget.courseId, widget.lessonId);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CourseQuizScreen(repository: repo, courseId: widget.courseId, title: l.title, attempt: attempt)));
      if (mounted) {
        _tracker?.dispose();
        _tracker = null;
        _ui?.cancel();
        await _load();
      }
    } on ApiException catch (e) {
      if (mounted) courseSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Assignment ─────────────────────────────────────────────────────────

  final _text = TextEditingController();
  final List<PlatformFile> _files = [];

  Widget _assignment(CourseLessonOpen l) {
    final a = l.assignment ?? const {};
    final s = Map<String, dynamic>.from(a['settings'] as Map? ?? const {});
    final subs = (a['submissions'] as List? ?? const []).whereType<Map>().toList();
    return ListView(controller: _scroll, padding: const EdgeInsets.all(16), children: [
      HtmlWidget('${l.payload['html'] ?? ''}'),
      Text('Marked out of ${s['max_marks']}${s['pass_marks'] != null ? ' · pass at ${s['pass_marks']}' : ''}${s['due_date'] != null ? ' · due ${s['due_date']}' : ''}',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
      ..._resources(l),
      for (final sub in subs)
        Card(
          elevation: 0,
          margin: const EdgeInsets.only(top: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: AppColors.border)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Hand-in ${sub['attempt_no']} · ${sub['submitted'] ?? ''}${sub['is_late'] == true ? ' · late' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
              if (sub['status'] == 'graded')
                Text('${sub['marks']} of ${sub['max_marks']}${sub['passed'] == true ? ' · pass' : (sub['passed'] == false ? ' · not a pass yet' : '')}',
                    style: TextStyle(color: sub['passed'] == false ? AppColors.error : AppColors.success, fontWeight: FontWeight.w700))
              else
                Text('Waiting to be marked', style: TextStyle(color: AppColors.textSecondary)),
              if (sub['feedback'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Feedback: ${sub['feedback']}')),
              if ((sub['files'] as List? ?? const []).isNotEmpty) Text('Files: ${(sub['files'] as List).join(', ')}', style: const TextStyle(fontSize: 12)),
            ]),
          ),
        ),
      const SizedBox(height: 14),
      if (a['can_submit'] == true) ...[
        const Text('Hand in', style: TextStyle(fontWeight: FontWeight.w800)),
        if (s['allow_text'] != false) TextField(controller: _text, maxLines: 5, decoration: const InputDecoration(hintText: 'Write your answer')),
        if (s['allow_files'] != false) ...[
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            for (final f in _files) Chip(label: Text(f.name), onDeleted: () => setState(() => _files.remove(f))),
            ActionChip(
              avatar: const Icon(Icons.attach_file, size: 18),
              label: const Text('Add a file'),
              onPressed: _files.length >= ((a['max_files'] as num?)?.toInt() ?? 5)
                  ? null
                  : () async {
                      final r = await FilePicker.platform.pickFiles(allowMultiple: true, withData: false);
                      if (r != null && mounted) setState(() => _files.addAll(r.files.where((f) => f.path != null)));
                    },
            ),
          ]),
          Text('Each file up to 50 MB.', style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
        ],
        const SizedBox(height: 10),
        FilledButton.icon(onPressed: _busy ? null : () => _handIn(l), icon: const Icon(Icons.upload_outlined), label: const Text('Hand in')),
      ] else if (a['why_not'] != null)
        Text('${a['why_not']}', style: TextStyle(color: AppColors.textSecondary)),
    ]);
  }

  Future<void> _handIn(CourseLessonOpen l) async {
    if (_text.text.trim().isEmpty && _files.isEmpty) {
      courseSnack(context, 'Write something or add a file first.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final files = <MultipartFile>[for (final f in _files) await MultipartFile.fromFile(f.path!, filename: f.name)];
      final msg = await repo.handIn(widget.courseId, widget.lessonId, text: _text.text, files: files);
      if (!mounted) return;
      courseSnack(context, msg);
      _text.clear();
      _files.clear();
      _tracker?.dispose();
      _tracker = null;
      _ui?.cancel();
      await _load();
    } on ApiException catch (e) {
      if (mounted) courseSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Footer & banners ───────────────────────────────────────────────────

  Widget _footer(CourseLessonOpen l) {
    Widget? mid;
    if (_done) {
      mid = Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.check_circle, color: AppColors.success, size: 18), const SizedBox(width: 4), const Text('Completed')]);
    } else if (l.tracked && l.needsMarkComplete && _tracker != null) {
      final left = (l.minRead ?? 0) - _tracker!.activeSeconds;
      mid = FilledButton(
        onPressed: left > 0 || _busy || _takenOver ? null : _complete,
        child: Text(left > 0 ? 'Mark complete in ${left >= 60 ? '${(left / 60).ceil()} min' : '$left s'}' : 'Mark complete'),
      );
    }
    final next = l.next;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        decoration: BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.border))),
        child: Row(children: [
          IconButton(
            tooltip: 'Previous',
            onPressed: l.prev != null && l.prev!.state == 'open' ? () => _go(l.prev!.id) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(child: Center(child: mid ?? const SizedBox.shrink())),
          if (next != null)
            next.state == 'open'
                ? TextButton.icon(onPressed: () => _go(next.id), icon: const Text('Next'), label: const Icon(Icons.chevron_right))
                : const IconButton(tooltip: 'Locked', onPressed: null, icon: Icon(Icons.lock_outline))
          else
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Finish')),
        ]),
      ),
    );
  }

  Widget _banner(String text, String? action, VoidCallback? onAction) => Container(
        width: double.infinity,
        color: const Color(0xFFFEF3C7),
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5))),
          if (action != null) TextButton(onPressed: onAction, child: Text(action)),
        ]),
      );

  Widget _offline() => Container(
        width: double.infinity,
        color: const Color(0xFFE0F2FE),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(children: [
          const Icon(Icons.cloud_off, size: 16),
          const SizedBox(width: 6),
          Expanded(child: Text('Offline — your learning time is saved on the phone and sent when you are back online.', style: const TextStyle(fontSize: 12))),
        ]),
      );
}
