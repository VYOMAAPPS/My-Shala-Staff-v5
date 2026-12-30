// lib/features/courses/teach/teach_repository.dart
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';

/// The instructor side of Online Courses — `/staff/courses/teach/*`. Every
/// course is checked server-side against "may this login run it" (the same rule
/// as the web panel), so a teacher only ever sees the courses they teach.
/// Rows are plain maps: the server already formats every number and label.
class TeachRepository {
  TeachRepository(this._api);
  final ApiClient _api;
  static const _base = '/staff/courses/teach';

  Map<String, dynamic> _map(Response res) => res.data is Map ? Map<String, dynamic>.from(res.data as Map) : <String, dynamic>{};
  List<Map<String, dynamic>> _list(dynamic v) => (v is List ? v : const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  Future<Map<String, dynamic>> _call(Future<Response> Function() fn) async {
    try {
      return _map(await fn());
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    } catch (e) {
      throw ApiException.from(e);
    }
  }

  Future<Map<String, dynamic>> _get(String p, [Map<String, dynamic>? q]) => _call(() => _api.dio.get('$_base$p', queryParameters: q));
  Future<Map<String, dynamic>> _post(String p, [Map<String, dynamic>? d]) => _call(() => _api.dio.post('$_base$p', data: d ?? const {}));

  /// My courses + totals.
  Future<({List<Map<String, dynamic>> courses, Map<String, dynamic> totals})> courses() async {
    final r = await _get('');
    return (courses: _list(r['courses']), totals: Map<String, dynamic>.from(r['totals'] as Map? ?? const {}));
  }

  Future<List<Map<String, dynamic>>> learners(int courseId, {String status = ''}) async =>
      _list((await _get('/$courseId/learners', {if (status.isNotEmpty) 'status': status}))['learners']);

  Future<List<Map<String, dynamic>>> atRisk() async => _list((await _get('/at-risk'))['learners']);

  Future<String> remind(List<int> enrollmentIds) async => '${(await _post('/remind', {'enrollment_ids': enrollmentIds}))['message'] ?? 'Sent.'}';

  Future<({List<Map<String, dynamic>> answers, List<Map<String, dynamic>> submissions})> marking() async {
    final r = await _get('/marking');
    return (answers: _list(r['answers']), submissions: _list(r['submissions']));
  }

  Future<String> gradeAnswer(int answerId, double marks, String? feedback) async =>
      '${(await _post('/marking/answers/$answerId', {'marks': marks, 'feedback': feedback}))['message'] ?? 'Marked.'}';

  Future<String> gradeSubmission(int submissionId, double marks, String? feedback) async =>
      '${(await _post('/marking/submissions/$submissionId', {'marks': marks, 'feedback': feedback}))['message'] ?? 'Marked.'}';

  Future<Uint8List> submissionFile(int submissionId, int index) async {
    try {
      final res = await _api.dio.get<List<int>>('$_base/submissions/$submissionId/files/$index', options: Options(responseType: ResponseType.bytes));
      return Uint8List.fromList(res.data ?? const []);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<List<Map<String, dynamic>>> questions(int courseId, {String filter = 'open'}) async =>
      _list((await _get('/$courseId/questions', {'filter': filter}))['questions']);

  Future<String> answer(int questionId, String body) async => '${(await _post('/questions/$questionId/answers', {'body': body}))['message'] ?? 'Posted.'}';

  Future<String> qaAct(int questionId, String action, {int? answerId}) async =>
      '${(await _post('/questions/$questionId/act', {'action': action, 'answer_id': answerId}))['message'] ?? 'Saved.'}';

  Future<({List<Map<String, dynamic>> items, bool pushOn})> announcements(int courseId) async {
    final r = await _get('/$courseId/announcements');
    return (items: _list(r['announcements']), pushOn: r['push_on'] == true);
  }

  Future<String> announce(int courseId, String title, String body) async =>
      '${(await _post('/$courseId/announcements', {'title': title, 'body': body}))['message'] ?? 'Posted.'}';

  Future<String> deleteAnnouncement(int id) async =>
      '${(await _call(() => _api.dio.delete('$_base/announcements/$id')))['message'] ?? 'Removed.'}';

  Future<({Map<String, dynamic> summary, List<Map<String, dynamic>> reviews})> reviews(int courseId) async {
    final r = await _get('/$courseId/reviews');
    return (summary: Map<String, dynamic>.from(r['summary'] as Map? ?? const {}), reviews: _list(r['reviews']));
  }

  Future<String> replyReview(int reviewId, String? reply) async =>
      '${(await _post('/reviews/$reviewId/reply', {'reply': reply}))['message'] ?? 'Saved.'}';
}
