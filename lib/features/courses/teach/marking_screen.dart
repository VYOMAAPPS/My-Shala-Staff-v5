// lib/features/courses/teach/marking_screen.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/config/app_colors.dart';
import '../../../shared/widgets/api_error_widget.dart';
import '../presentation/course_widgets.dart';
import 'teach_repository.dart';

/// The marking queue for my courses, oldest first: quiz answers no machine can
/// mark (paragraph, open short answer) and assignment hand-ins. Marks go
/// through the same services as the web queue (completion, scores, notices).
class MarkingScreen extends StatefulWidget {
  const MarkingScreen({super.key, required this.repo});
  final TeachRepository repo;

  @override
  State<MarkingScreen> createState() => _MarkingScreenState();
}

class _MarkingScreenState extends State<MarkingScreen> {
  late Future<({List<Map<String, dynamic>> answers, List<Map<String, dynamic>> submissions})> _future = widget.repo.marking();

  void _load() => setState(() => _future = widget.repo.marking());

  Future<void> _grade({required String title, required double max, double? pass, required Future<String> Function(double, String?) save}) async {
    final marks = TextEditingController();
    final feedback = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: marks,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'Marks (out of ${_n(max)})', helperText: pass != null ? 'Pass at ${_n(pass)}' : null),
          ),
          TextField(controller: feedback, maxLines: 3, maxLength: 2000, decoration: const InputDecoration(labelText: 'Feedback (optional)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    final m = double.tryParse(marks.text.trim());
    if (m == null || m < 0 || m > max) {
      if (mounted) courseSnack(context, 'Enter marks between 0 and ${_n(max)}.', error: true);
      return;
    }
    try {
      final msg = await save(m, feedback.text.trim().isEmpty ? null : feedback.text.trim());
      if (mounted) courseSnack(context, msg);
      _load();
    } on ApiException catch (e) {
      if (mounted) courseSnack(context, e.message, error: true);
    }
  }

  Future<void> _openFile(int submissionId, int index, String name) async {
    try {
      final bytes = await widget.repo.submissionFile(submissionId, index);
      if (name.toLowerCase().endsWith('.pdf')) {
        if (mounted) openCoursePdf(context, name, name, () async => bytes);
        return;
      }
      final file = File('${(await getTemporaryDirectory()).path}/$name');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: name));
    } on ApiException catch (e) {
      if (mounted) courseSnack(context, e.message, error: true);
    }
  }

  static String _n(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('To mark')),
      body: FutureBuilder(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return ApiErrorWidget(error: snap.error!, onRetry: _load);
          final answers = snap.data!.answers;
          final subs = snap.data!.submissions;
          if (answers.isEmpty && subs.isEmpty) {
            return const Center(child: CourseEmpty(title: 'All marked', message: 'Answers and hand-ins waiting for you appear here.', icon: Icons.task_alt));
          }
          return RefreshIndicator(
            onRefresh: () async => _load(),
            child: ListView(padding: const EdgeInsets.all(12), children: [
              if (subs.isNotEmpty) const _Head('Assignments'),
              for (final s in subs)
                _card(
                  head: '${s['learner']}',
                  sub: '${s['course']} · ${s['lesson']} · hand-in ${s['attempt_no']} · ${s['submitted'] ?? ''}${s['is_late'] == true ? ' · late' : ''}',
                  body: [
                    if (s['text'] != null) Text('${s['text']}'),
                    for (final f in (s['files'] as List? ?? const []).whereType<Map>())
                      TextButton.icon(
                        style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                        onPressed: () => _openFile((s['id'] as num).toInt(), (f['index'] as num).toInt(), '${f['name']}'),
                        icon: const Icon(Icons.attach_file, size: 18),
                        label: Text('${f['name']}'),
                      ),
                  ],
                  onMark: () => _grade(
                    title: 'Mark: ${s['lesson']}',
                    max: (s['max_marks'] as num?)?.toDouble() ?? 10,
                    pass: (s['pass_marks'] as num?)?.toDouble(),
                    save: (m, fb) => widget.repo.gradeSubmission((s['id'] as num).toInt(), m, fb),
                  ),
                ),
              if (answers.isNotEmpty) const _Head('Quiz answers'),
              for (final a in answers)
                _card(
                  head: '${a['learner']}',
                  sub: '${a['course']} · ${a['lesson']} · attempt ${a['attempt_no']} · ${a['submitted'] ?? ''}',
                  body: [
                    HtmlWidget('${a['question'] ?? ''}'),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8)),
                      child: Text('${a['response']}'.isEmpty ? '(no answer)' : '${a['response']}'),
                    ),
                  ],
                  onMark: () => _grade(
                    title: 'Mark the answer',
                    max: (a['max_marks'] as num?)?.toDouble() ?? 1,
                    save: (m, fb) => widget.repo.gradeAnswer((a['id'] as num).toInt(), m, fb),
                  ),
                ),
            ]),
          );
        },
      ),
    );
  }

  Widget _card({required String head, required String sub, required List<Widget> body, required VoidCallback onMark}) => Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.border)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(head, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(sub, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(height: 6),
            ...body,
            Align(alignment: Alignment.centerRight, child: FilledButton.tonal(onPressed: onMark, child: const Text('Mark'))),
          ]),
        ),
      );
}

class _Head extends StatelessWidget {
  const _Head(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 8), child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)));
}
