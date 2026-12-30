// lib/features/courses/presentation/course_quiz_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';

import '../../../core/config/app_colors.dart';
import '../../../core/api/api_exception.dart';
import '../../../shared/widgets/api_error_widget.dart';
import '../quiz/exam_question.dart';
import '../quiz/answer_review.dart';
import '../quiz/question_input.dart';
import '../data/course_repository.dart';
import 'course_widgets.dart';

/// A course quiz attempt. The paper is the server's `studentPayload()` — the
/// same shapes as the Online Exam app, so the existing [QuestionInput] widget
/// renders all nine types. Each answer is saved as it changes; the server owns
/// the clock (an answer after the deadline submits the attempt as it stands).
class CourseQuizScreen extends StatefulWidget {
  const CourseQuizScreen({super.key, required this.repository, required this.courseId, required this.title, required this.attempt});
  final CourseRepository repository;
  final int courseId;
  final String title;
  final Map<String, dynamic> attempt;

  @override
  State<CourseQuizScreen> createState() => _CourseQuizScreenState();
}

class _CourseQuizScreenState extends State<CourseQuizScreen> {
  late final int _attemptId = (widget.attempt['id'] as num).toInt();
  late final List<Map<String, dynamic>> _raw =
      (widget.attempt['questions'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  late final List<ExamQuestion> _questions = _raw.map(ExamQuestion.fromJson).toList();
  final Map<int, dynamic> _answers = {};
  final Map<int, Timer> _debounce = {};
  int? _remaining;
  Timer? _clock;
  bool _submitting = false;
  int _saving = 0;

  @override
  void initState() {
    super.initState();
    for (final q in _raw) {
      if (q['saved'] != null) _answers[(q['id'] as num).toInt()] = q['saved'];
    }
    _remaining = widget.attempt['is_timed'] == true ? (widget.attempt['remaining_seconds'] as num?)?.toInt() : null;
    if (_remaining != null) {
      _clock = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _remaining = (_remaining ?? 0) - 1);
        if ((_remaining ?? 1) <= 0) {
          _clock?.cancel();
          _submit(auto: true);
        }
      });
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    for (final t in _debounce.values) {
      t.cancel();
    }
    super.dispose();
  }

  void _changed(int qid, dynamic answer) {
    _answers[qid] = answer;
    _debounce[qid]?.cancel();
    _debounce[qid] = Timer(const Duration(milliseconds: 700), () => _save(qid));
  }

  Future<void> _save(int qid) async {
    setState(() => _saving++);
    try {
      final left = await widget.repository.saveAnswer(widget.courseId, _attemptId, qid, _answers[qid]);
      if (left != null && mounted) setState(() => _remaining = left);
    } on ApiException catch (e) {
      if (mounted) courseSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving--);
    }
  }

  Future<void> _submit({bool auto = false}) async {
    if (_submitting) return;
    if (!auto) {
      final answered = _questions.where((q) => ExamAnswer.isAnswered(_answers[q.id])).length;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Submit the quiz?'),
          content: Text('You answered $answered of ${_questions.length}.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep going')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _submitting = true);
    try {
      // Flush answers still waiting on the debounce.
      for (final e in _debounce.entries.toList()) {
        if (e.value.isActive) {
          e.value.cancel();
          await _save(e.key);
        }
      }
      final (msg, result) = await widget.repository.submitQuiz(widget.courseId, _attemptId);
      if (!mounted) return;
      courseSnack(context, auto ? 'Time is up — your answers were submitted. $msg' : msg);
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => CourseQuizResultScreen(repository: widget.repository, courseId: widget.courseId, attemptId: _attemptId, initial: result),
      ));
    } on ApiException catch (e) {
      if (mounted) {
        courseSnack(context, e.message, error: true);
        setState(() => _submitting = false);
      }
    }
  }

  String _clockText(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (_remaining != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(_clockText(_remaining! < 0 ? 0 : _remaining!),
                    style: TextStyle(fontWeight: FontWeight.w800, color: (_remaining ?? 0) < 60 ? Colors.red.shade200 : null)),
              ),
            ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        itemCount: _questions.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          final q = _questions[i];
          return Card(
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: AppColors.border)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Question ${i + 1} · ${q.marks} ${q.marks == 1 ? 'mark' : 'marks'}', style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w700)),
                if (q.passageHtml != null) Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8)),
                  child: HtmlWidget(q.passageHtml!),
                ),
                HtmlWidget(q.questionText),
                QuestionInput(question: q, initialAnswer: _answers[q.id], onChanged: (a) => _changed(q.id, a)),
              ]),
            ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(child: Text(_saving > 0 ? 'Saving…' : 'Answers save as you go.', style: TextStyle(color: AppColors.textSecondary, fontSize: 12))),
            FilledButton.icon(
              onPressed: _submitting ? null : () => _submit(),
              icon: _submitting ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
              label: const Text('Submit'),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A submitted attempt: score and — when the quiz's policy allows — each answer
/// against the correct one (the Online Exam's [AnswerReview]).
class CourseQuizResultScreen extends StatefulWidget {
  const CourseQuizResultScreen({super.key, required this.repository, required this.courseId, required this.attemptId, this.initial});
  final CourseRepository repository;
  final int courseId;
  final int attemptId;
  final Map<String, dynamic>? initial;

  @override
  State<CourseQuizResultScreen> createState() => _CourseQuizResultScreenState();
}

class _CourseQuizResultScreenState extends State<CourseQuizResultScreen> {
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.initial != null ? Future.value(widget.initial!) : widget.repository.quizResult(widget.courseId, widget.attemptId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Quiz result')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) {
            return ApiErrorWidget(error: snap.error!, onRetry: () => setState(() => _future = widget.repository.quizResult(widget.courseId, widget.attemptId)));
          }
          final r = snap.data!;
          final pending = r['status'] == 'pending_review';
          final passed = r['passed'] == true;
          final rows = (r['questions'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
          return ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              elevation: 0,
              color: pending ? const Color(0xFFFEF3C7) : (passed ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  Text(pending ? 'Being marked' : '${r['percentage'] ?? 0} %', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 28)),
                  Text(pending
                      ? 'Some answers are marked by your instructor. Your score appears once they are.'
                      : '${passed ? 'Passed' : 'Not passed'} · pass mark ${r['pass_pct']} % · ${r['score'] ?? 0} of ${r['max_score'] ?? 0}'),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            if (r['reveal'] != true)
              Text('Answers are shown according to the quiz\'s rules (for example after a pass, or after your last attempt).',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            for (var i = 0; i < rows.length; i++) _row(i, rows[i]),
          ]);
        },
      ),
    );
  }

  Widget _row(int i, Map<String, dynamic> q) {
    final status = '${q['status']}';
    final color = switch (status) { 'correct' => AppColors.success, 'incorrect' => AppColors.error, 'pending' => const Color(0xFFB45309), _ => AppColors.textSecondary };
    final review = q['review'] is Map ? Map<String, dynamic>.from(q['review'] as Map) : null;
    if (review != null && q['solution_html'] != null) review['solution_html'] ??= q['solution_html'];
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: AppColors.border)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Question ${i + 1}', style: const TextStyle(fontWeight: FontWeight.w700))),
            Text(status == 'pending' ? 'Being marked' : '${q['marks_awarded'] ?? 0} / ${q['marks']}', style: TextStyle(color: color, fontWeight: FontWeight.w700)),
          ]),
          HtmlWidget('${q['question_text'] ?? ''}'),
          if (review != null) AnswerReview(type: '${q['question_type']}', review: review),
          if (q['feedback'] != null) Text('Feedback: ${q['feedback']}', style: const TextStyle(fontStyle: FontStyle.italic)),
        ]),
      ),
    );
  }
}
