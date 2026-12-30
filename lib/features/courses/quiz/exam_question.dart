// A question served to the student, across all nine types.
//
// P5: this used to model only `Map<String,String> options` (single-choice MCQ),
// so the app could not render the other eight types the backend now serves. It
// is now type-aware — each type carries just the fields its renderer needs, all
// parsed defensively from the same `questionsFor()` payload the web player uses.

class ExamChoice {
  final String id;
  final String html;

  ExamChoice({required this.id, required this.html});

  factory ExamChoice.fromJson(Map<String, dynamic> json) => ExamChoice(
        id: (json['id'] ?? '').toString(),
        html: (json['html'] ?? '').toString(),
      );
}

class ExamBlank {
  final String n;
  final int width;

  ExamBlank({required this.n, required this.width});

  factory ExamBlank.fromJson(Map<String, dynamic> json) => ExamBlank(
        n: (json['n'] ?? '').toString(),
        width: (json['width'] as num?)?.toInt() ?? 12,
      );
}

class ExamAttachment {
  final String kind; // image | audio | video | pdf
  final String url;
  final String? caption;

  ExamAttachment({required this.kind, required this.url, this.caption});

  factory ExamAttachment.fromJson(Map<String, dynamic> json) => ExamAttachment(
        kind: (json['kind'] ?? '').toString(),
        url: (json['url'] ?? '').toString(),
        caption: json['caption'] as String?,
      );
}

class ExamQuestion {
  final int id;
  final String type; // question_type: mcq_single, mcq_multi, true_false, …
  final String questionText;
  final num marks;

  // Type-specific fields — only the ones this type uses are populated.
  final List<ExamChoice> choices; // mcq_single, mcq_multi, true_false
  final int? selectCount; // mcq_multi
  final List<ExamChoice> left; // match_following
  final List<ExamChoice> right; // match_following
  final List<ExamChoice> items; // ordering
  final String template; // fill_blanks
  final List<ExamBlank> blanks; // fill_blanks
  final int maxLength; // short_answer
  final String? passageHtml; // comprehension child
  final List<ExamAttachment> attachments;

  /// Only served in practice mode (and when a paper opts in) — exams hide it,
  /// because knowing a question is Hard changes whether a student attempts it.
  final String? difficulty;

  ExamQuestion({
    required this.id,
    required this.type,
    required this.questionText,
    required this.marks,
    this.difficulty,
    this.choices = const [],
    this.selectCount,
    this.left = const [],
    this.right = const [],
    this.items = const [],
    this.template = '',
    this.blanks = const [],
    this.maxLength = 200,
    this.passageHtml,
    this.attachments = const [],
  });

  bool get isContainer => type == 'comprehension';

  static List<ExamChoice> _choices(dynamic raw) => (raw as List? ?? [])
      .whereType<Map>()
      .map((e) => ExamChoice.fromJson(Map<String, dynamic>.from(e)))
      .toList();

  factory ExamQuestion.fromJson(Map<String, dynamic> json) {
    return ExamQuestion(
      id: (json['id'] as num?)?.toInt() ?? 0,
      type: (json['question_type'] ?? 'mcq_single').toString(),
      questionText: json['question'] as String? ?? '',
      marks: (json['marks'] as num?) ?? 0,
      difficulty: json['difficulty']?.toString(),
      choices: _choices(json['choices']),
      selectCount: (json['select_count'] as num?)?.toInt(),
      left: _choices(json['left']),
      right: _choices(json['right']),
      items: _choices(json['items']),
      template: (json['template'] ?? '').toString(),
      blanks: (json['blanks'] as List? ?? [])
          .whereType<Map>()
          .map((e) => ExamBlank.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      maxLength: (json['max_length'] as num?)?.toInt() ?? 200,
      passageHtml: json['passage_html'] as String?,
      attachments: (json['attachments'] as List? ?? [])
          .whereType<Map>()
          .map((e) => ExamAttachment.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

/// Helpers over the structured answer shape (the value stored per question in
/// ActiveExamState.answers). Each shape mirrors exactly what the matching
/// backend QuestionType::normalizeResponse() accepts.
class ExamAnswer {
  /// True when the student has entered a real answer (not an empty map).
  static bool isAnswered(dynamic answer) {
    if (answer == null) return false;
    if (answer is Map) {
      if (answer.isEmpty) return false;
      final v = answer.values.first;
      if (v is String) return v.trim().isNotEmpty;
      if (v is List) return v.isNotEmpty;
      if (v is Map) return v.isNotEmpty;
      return v != null;
    }
    if (answer is String) return answer.trim().isNotEmpty;
    return true;
  }
}
