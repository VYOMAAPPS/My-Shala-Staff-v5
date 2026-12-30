// Read-only, per-type review of one answer — the app counterpart of the web
// _answer_review partial. Renders student-answer-vs-correct for every question
// type from the `review` payload the result API returns, so a match/ordering/
// blanks answer is actually reviewable after the exam (not just MCQ).

import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';

class AnswerReview extends StatelessWidget {
  final String type;
  final Map<String, dynamic> review;

  const AnswerReview({super.key, required this.type, required this.review});

  static const _ok = Color(0xFF1E7E46);
  static const _bad = Color(0xFFA93226);

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[_byType(context)];

    final solution = review['solution_html']?.toString();
    if (solution != null && solution.trim().isNotEmpty) {
      children.add(const SizedBox(height: 8));
      children.add(_labelled('Solution', HtmlWidget(solution)));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }

  Widget _byType(BuildContext context) {
    switch (type) {
      case 'mcq_single':
        return _singleChoice();
      case 'mcq_multi':
        return _multiChoice();
      case 'true_false':
        return _trueFalse();
      case 'match_following':
        return _match();
      case 'ordering':
        return _ordering();
      case 'fill_blanks':
        return _blanks();
      case 'short_answer':
        return _shortAnswer();
      case 'paragraph':
        return _paragraph();
      default:
        return const Text('Review not available for this question type.');
    }
  }

  // ── choice types ─────────────────────────────────────────────────────────
  Widget _singleChoice() {
    final correct = review['correct_choice']?.toString();
    final picked = review['submitted_choice']?.toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _choices().map((c) {
        final isCorrect = c['id'] == correct;
        final isPicked = c['id'] == picked;
        return _optionRow(c['html'], isCorrect, isPicked);
      }).toList(),
    );
  }

  Widget _multiChoice() {
    final correct = _stringList(review['correct_choices']);
    final picked = _stringList(review['submitted_choices']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _choices().map((c) {
        final isCorrect = correct.contains(c['id']);
        final isPicked = picked.contains(c['id']);
        return _optionRow(c['html'], isCorrect, isPicked);
      }).toList(),
    );
  }

  Widget _optionRow(String? html, bool isCorrect, bool isPicked) {
    IconData? icon;
    Color? color;
    if (isCorrect) {
      icon = Icons.check_circle;
      color = _ok;
    } else if (isPicked) {
      icon = Icons.cancel;
      color = _bad;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon ?? Icons.radio_button_unchecked, size: 18, color: color ?? Colors.grey.shade400),
        const SizedBox(width: 8),
        Expanded(child: HtmlWidget(html ?? '')),
        if (isPicked)
          const Padding(
            padding: EdgeInsets.only(left: 4),
            child: Text('you', style: TextStyle(fontSize: 11, color: Colors.grey)),
          ),
      ]),
    );
  }

  Widget _trueFalse() {
    String fmt(dynamic v) => v == null ? '—' : ((v == true || v == 'true') ? 'True' : 'False');
    final sv = review['submitted_value'];
    final cv = review['correct_value'];
    final right = fmt(sv) == fmt(cv);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Text('Your answer: '),
        Text(fmt(sv), style: TextStyle(fontWeight: FontWeight.bold, color: right ? _ok : _bad)),
      ]),
      Row(children: [
        const Text('Correct answer: '),
        Text(fmt(cv), style: const TextStyle(fontWeight: FontWeight.bold, color: _ok)),
      ]),
    ]);
  }

  // ── match / ordering ───────────────────────────────────────────────────────
  Widget _match() {
    final rightMap = {for (final r in _list(review['right'])) r['id']: r['html']};
    final sub = _asMap(review['submitted_pairs']);
    final cor = _asMap(review['correct_pairs']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _list(review['left']).map((l) {
        final id = l['id'];
        final yours = sub[id]?.toString();
        final right = cor[id]?.toString();
        final ok = yours != null && yours == right;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(_strip(l['html']))),
            const Icon(Icons.arrow_forward, size: 14, color: Colors.grey),
            Expanded(
              child: Text(yours != null ? _strip(rightMap[yours]) : '—',
                  style: TextStyle(color: ok ? _ok : _bad)),
            ),
            Expanded(
              child: Text(right != null ? _strip(rightMap[right]) : '—',
                  style: const TextStyle(color: _ok)),
            ),
          ]),
        );
      }).toList(),
    );
  }

  Widget _ordering() {
    final itemMap = {for (final it in _list(review['items'])) it['id']: it['html']};
    final so = _stringList(review['submitted_order']);
    final co = _stringList(review['correct_order']);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: _labelled('Your order', _orderedList(so, itemMap))),
      const SizedBox(width: 12),
      Expanded(child: _labelled('Correct order', _orderedList(co, itemMap, color: _ok))),
    ]);
  }

  Widget _orderedList(List<String> ids, Map itemMap, {Color? color}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < ids.length; i++)
          Text('${i + 1}. ${_strip(itemMap[ids[i]])}', style: TextStyle(color: color)),
      ],
    );
  }

  Widget _blanks() {
    final sub = _asMap(review['submitted_blanks']);
    final acc = _asMap(review['accepted_blanks']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: acc.entries.map((e) {
        final yours = sub[e.key]?.toString();
        final accepted = _stringList(e.value);
        final ok = yours != null &&
            accepted.map((a) => a.toLowerCase().trim()).contains(yours.toLowerCase().trim());
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Text('${e.key}. '),
            Expanded(
                child: Text(yours?.isNotEmpty == true ? yours! : '—',
                    style: TextStyle(color: ok ? _ok : _bad))),
            Expanded(child: Text(accepted.join(' / '), style: const TextStyle(color: _ok))),
          ]),
        );
      }).toList(),
    );
  }

  Widget _shortAnswer() {
    final accepted = _stringList(review['accepted_answers']);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Your answer: ${review['submitted_text'] ?? '—'}',
          style: const TextStyle(fontWeight: FontWeight.w600)),
      if (accepted.isNotEmpty)
        Text('Accepted: ${accepted.join(' / ')}', style: const TextStyle(color: Colors.grey)),
    ]);
  }

  Widget _paragraph() {
    final rubric = review['rubric_html']?.toString();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _labelled('Your answer', Text(review['submitted_text']?.toString() ?? '—')),
      if (rubric != null && rubric.trim().isNotEmpty) ...[
        const SizedBox(height: 6),
        _labelled('Marking guide', HtmlWidget(rubric)),
      ],
    ]);
  }

  // ── helpers ────────────────────────────────────────────────────────────────
  Widget _labelled(String label, Widget child) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w600)),
          child,
        ],
      );

  List<Map> _choices() => _list(review['choices']);

  static List<Map> _list(dynamic v) =>
      (v is List) ? v.whereType<Map>().toList() : const [];

  static Map _asMap(dynamic v) => v is Map ? v : const {};

  static List<String> _stringList(dynamic v) =>
      (v is List) ? v.map((e) => e.toString()).toList() : const [];

  static String _strip(dynamic s) =>
      (s?.toString() ?? '').replaceAll(RegExp(r'<[^>]*>'), '').trim();
}
