// The answer widget for one question, chosen by its type — the app counterpart
// of the web _answer_input partial. Each branch reports its answer through
// `onChanged` in the exact raw shape the matching backend
// QuestionType::normalizeResponse() accepts, so the app and the grader agree.

import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'exam_question.dart';

class QuestionInput extends StatefulWidget {
  final ExamQuestion question;
  final dynamic initialAnswer;
  final ValueChanged<dynamic> onChanged;

  const QuestionInput({
    super.key,
    required this.question,
    required this.initialAnswer,
    required this.onChanged,
  });

  @override
  State<QuestionInput> createState() => _QuestionInputState();
}

class _QuestionInputState extends State<QuestionInput> {
  String? _single; // mcq_single, true_false
  final Set<String> _multi = {}; // mcq_multi
  final Map<String, String> _pairs = {}; // match_following (leftId -> rightId)
  List<ExamChoice> _order = []; // ordering
  final Map<String, TextEditingController> _blanks = {}; // fill_blanks
  TextEditingController? _text; // short_answer, paragraph

  @override
  void initState() {
    super.initState();
    _restore(widget.initialAnswer);
  }

  void _restore(dynamic a) {
    final q = widget.question;
    switch (q.type) {
      case 'mcq_single':
        _single = (a is Map) ? a['choice']?.toString() : null;
        break;
      case 'true_false':
        final v = (a is Map) ? a['value'] : null;
        _single = v == null ? null : ((v == true || v == 'true') ? 'true' : 'false');
        break;
      case 'mcq_multi':
        if (a is Map && a['choices'] is List) {
          _multi.addAll((a['choices'] as List).map((e) => e.toString()));
        }
        break;
      case 'match_following':
        if (a is Map && a['pairs'] is Map) {
          (a['pairs'] as Map).forEach((k, v) => _pairs[k.toString()] = v.toString());
        }
        break;
      case 'ordering':
        final saved = (a is Map && a['order'] is List)
            ? (a['order'] as List).map((e) => e.toString()).toList()
            : <String>[];
        if (saved.isEmpty) {
          _order = List.of(q.items);
        } else {
          // Reorder the items to the saved order, appending any not listed.
          final byId = {for (final it in q.items) it.id: it};
          _order = [
            for (final id in saved)
              if (byId.containsKey(id)) byId[id]!,
            for (final it in q.items)
              if (!saved.contains(it.id)) it,
          ];
        }
        break;
      case 'fill_blanks':
        final saved = (a is Map && a['blanks'] is Map) ? a['blanks'] as Map : const {};
        for (final b in q.blanks) {
          _blanks[b.n] = TextEditingController(text: saved[b.n]?.toString() ?? '');
        }
        break;
      case 'short_answer':
      case 'paragraph':
        final t = (a is Map) ? a['text']?.toString() : null;
        _text = TextEditingController(text: t ?? '');
        break;
    }
  }

  @override
  void dispose() {
    for (final c in _blanks.values) {
      c.dispose();
    }
    _text?.dispose();
    super.dispose();
  }

  // ── emit the raw shape ──────────────────────────────────────────────────
  void _emit() {
    final q = widget.question;
    dynamic answer;
    switch (q.type) {
      case 'mcq_single':
        answer = _single == null ? null : {'choice': _single};
        break;
      case 'true_false':
        answer = _single == null ? null : {'value': _single};
        break;
      case 'mcq_multi':
        answer = _multi.isEmpty ? null : {'choices': _multi.toList()};
        break;
      case 'match_following':
        answer = _pairs.isEmpty ? null : {'pairs': Map<String, String>.from(_pairs)};
        break;
      case 'ordering':
        answer = _order.isEmpty ? null : {'order': _order.map((e) => e.id).toList()};
        break;
      case 'fill_blanks':
        final filled = <String, String>{};
        _blanks.forEach((n, c) {
          if (c.text.trim().isNotEmpty) filled[n] = c.text;
        });
        answer = filled.isEmpty ? null : {'blanks': filled};
        break;
      case 'short_answer':
      case 'paragraph':
        final t = _text?.text ?? '';
        answer = t.trim().isEmpty ? null : {'text': t};
        break;
    }
    widget.onChanged(answer);
  }

  @override
  Widget build(BuildContext context) {
    switch (widget.question.type) {
      case 'mcq_single':
      case 'true_false':
        return _buildSingle();
      case 'mcq_multi':
        return _buildMulti();
      case 'match_following':
        return _buildMatch();
      case 'ordering':
        return _buildOrdering();
      case 'fill_blanks':
        return _buildBlanks();
      case 'short_answer':
        return _buildText(lines: 1);
      case 'paragraph':
        return _buildText(lines: 6);
      case 'comprehension':
        return const SizedBox.shrink();
      default:
        return const Text('This question type is not supported in this app version.');
    }
  }

  Widget _buildSingle() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widget.question.choices.map((c) {
        return RadioListTile<String>(
          contentPadding: EdgeInsets.zero,
          title: _html(c.html),
          value: c.id,
          groupValue: _single,
          onChanged: (v) => setState(() {
            _single = v;
            _emit();
          }),
        );
      }).toList(),
    );
  }

  Widget _buildMulti() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.question.selectCount != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Select ${widget.question.selectCount}.',
                style: Theme.of(context).textTheme.bodySmall),
          ),
        ...widget.question.choices.map((c) {
          return CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: _html(c.html),
            value: _multi.contains(c.id),
            onChanged: (v) => setState(() {
              if (v == true) {
                _multi.add(c.id);
              } else {
                _multi.remove(c.id);
              }
              _emit();
            }),
          );
        }),
      ],
    );
  }

  Widget _buildMatch() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widget.question.left.map((l) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(child: _html(l.html)),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: _pairs[l.id],
                  hint: const Text('Choose'),
                  items: widget.question.right
                      .map((r) => DropdownMenuItem(
                            value: r.id,
                            child: Text(_stripHtml(r.html), overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() {
                    if (v != null) _pairs[l.id] = v;
                    _emit();
                  }),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildOrdering() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Drag to put these in the correct order.',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          onReorder: (oldIndex, newIndex) => setState(() {
            if (newIndex > oldIndex) newIndex -= 1;
            final item = _order.removeAt(oldIndex);
            _order.insert(newIndex, item);
            _emit();
          }),
          children: [
            for (final it in _order)
              ListTile(
                key: ValueKey(it.id),
                leading: const Icon(Icons.drag_handle),
                title: _html(it.html),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildBlanks() {
    // Render the template, replacing each {{n}}/[[n]] with a small text field.
    final parts = _splitTemplate(widget.question.template);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: parts.map((p) {
        if (p.startsWith('#blank#')) {
          final n = p.substring(7);
          final c = _blanks[n] ??= TextEditingController();
          return SizedBox(
            width: 110,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: TextField(
                controller: c,
                decoration: const InputDecoration(isDense: true, border: UnderlineInputBorder()),
                onChanged: (_) => _emit(),
              ),
            ),
          );
        }
        return Text(p, style: const TextStyle(fontSize: 16, height: 1.8));
      }).toList(),
    );
  }

  Widget _buildText({required int lines}) {
    _text ??= TextEditingController();
    return TextField(
      controller: _text,
      maxLines: lines == 1 ? 1 : lines,
      maxLength: widget.question.type == 'short_answer' ? widget.question.maxLength : null,
      decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Your answer'),
      onChanged: (_) => _emit(),
    );
  }

  // ── helpers ─────────────────────────────────────────────────────────────
  Widget _html(String html) => HtmlWidget(html);

  static String _stripHtml(String s) =>
      s.replaceAll(RegExp(r'<[^>]*>'), '').trim();

  /// Split a fill-blank template into literal text and `#blank#<n>` markers.
  static List<String> _splitTemplate(String tpl) {
    final re = RegExp(r'\{\{\s*(\d+)\s*\}\}|\[\[\s*(\d+)\s*\]\]');
    final out = <String>[];
    var last = 0;
    for (final m in re.allMatches(tpl)) {
      if (m.start > last) out.add(_stripHtml(tpl.substring(last, m.start)));
      out.add('#blank#${m.group(1) ?? m.group(2)}');
      last = m.end;
    }
    if (last < tpl.length) out.add(_stripHtml(tpl.substring(last)));
    return out;
  }
}
