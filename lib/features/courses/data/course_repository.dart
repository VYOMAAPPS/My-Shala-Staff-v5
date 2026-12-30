// lib/features/courses/data/course_repository.dart
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import 'course_beat_queue.dart';
import 'course_models.dart';

/// Online Courses (P4) for a staff member AS A LEARNER (CPD / training) —
/// `/staff/courses/*`. The learner is the login's own staff record, so no call
/// carries a learner id. Failures come out as [ApiException] (422 = the
/// server's plain-English reason).
class CourseRepository {
  CourseRepository(this._api);

  final ApiClient _api;
  static const base = '/staff/courses';

  /// A key that keeps queued beats of different logins apart on one phone.
  String get learnerKey => '$base:me';

  Map<String, dynamic> _map(Response res) => res.data is Map ? Map<String, dynamic>.from(res.data as Map) : <String, dynamic>{};

  Future<Map<String, dynamic>> _get(String path, [Map<String, dynamic>? q]) async {
    try {
      return _map(await _api.dio.get('$base$path', queryParameters: q));
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    } catch (e) {
      throw ApiException.from(e);
    }
  }

  Future<Map<String, dynamic>> _post(String path, [Map<String, dynamic>? data]) async {
    try {
      return _map(await _api.dio.post('$base$path', data: data ?? const {}));
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    } catch (e) {
      throw ApiException.from(e);
    }
  }

  Future<Uint8List> _bytes(String url) async {
    try {
      final res = await _api.dio.get<List<int>>(url, options: Options(responseType: ResponseType.bytes));
      return Uint8List.fromList(res.data ?? const []);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    } catch (e) {
      throw ApiException.from(e);
    }
  }

  // ── Catalogue & course ─────────────────────────────────────────────────

  Future<CourseHome> home() async => CourseHome.fromJson(await _get(''));

  Future<CourseDetail> course(int courseId) async => CourseDetail.fromJson(await _get('/$courseId'));

  Future<String> enrol(int courseId) async => '${(await _post('/$courseId/enrol'))['message'] ?? 'Enrolled.'}';

  Future<(String, int?)> redeem(String code) async {
    final r = await _post('/redeem', {'code': code});
    return ('${r['message'] ?? 'Enrolled.'}', (r['course_id'] as num?)?.toInt());
  }

  // ── Player ─────────────────────────────────────────────────────────────

  /// Opening a lesson claims the player; queued beats under the old token go first.
  Future<CourseLessonOpen> openLesson(int courseId, int lessonId) async {
    await flushQueued();
    return CourseLessonOpen.fromJson(await _get('/$courseId/lessons/$lessonId'));
  }

  Future<String?> claim(int courseId) async => (await _post('/$courseId/claim'))['token']?.toString();

  /// One live beat; throws the raw [DioException] so the tracker can tell offline from 409.
  Future<Map<String, dynamic>> beatRaw(int courseId, int lessonId, Map<String, dynamic> beat) async =>
      _map(await _api.dio.post('$base/$courseId/lessons/$lessonId/beat', data: beat));

  Future<Map<String, dynamic>> complete(int courseId, int lessonId, String token) =>
      _post('/$courseId/lessons/$lessonId/complete', {'token': token});

  Future<int> flushQueued() async {
    var credited = 0;
    for (final b in await CourseBeatQueue.instance.batchesFor(learnerKey)) {
      try {
        final res = await _api.dio.post('$base/${b.courseId}/lessons/${b.lessonId}/beats', data: {
          'token': b.token,
          'sent_at': DateTime.now().millisecondsSinceEpoch ~/ 1000,
          'beats': b.beats,
        });
        credited += ((_map(res)['credited'] as num?) ?? 0).toInt();
        await CourseBeatQueue.instance.remove(b);
      } on DioException catch (e) {
        if (CourseBeatQueue.isOffline(e)) break;
        await CourseBeatQueue.instance.remove(b);
      }
    }
    return credited;
  }

  // ── Quizzes & assignments ──────────────────────────────────────────────

  Future<Map<String, dynamic>> startQuiz(int courseId, int lessonId) async =>
      Map<String, dynamic>.from((await _post('/$courseId/lessons/$lessonId/quiz/start'))['attempt'] as Map);

  Future<int?> saveAnswer(int courseId, int attemptId, int questionId, dynamic response) async {
    final r = await _post('/$courseId/attempts/$attemptId/answer', {'question_id': questionId, 'response': response});
    return (r['remaining'] as num?)?.toInt();
  }

  Future<(String, Map<String, dynamic>)> submitQuiz(int courseId, int attemptId) async {
    final r = await _post('/$courseId/attempts/$attemptId/submit');
    return ('${r['message'] ?? ''}', Map<String, dynamic>.from(r['result'] as Map));
  }

  Future<Map<String, dynamic>> quizResult(int courseId, int attemptId) async =>
      Map<String, dynamic>.from((await _get('/$courseId/attempts/$attemptId'))['result'] as Map);

  Future<String> handIn(int courseId, int lessonId, {String? text, List<MultipartFile> files = const []}) async {
    try {
      final form = FormData();
      if (text != null && text.trim().isNotEmpty) form.fields.add(MapEntry('text', text.trim()));
      for (final f in files) {
        form.files.add(MapEntry('files[]', f));
      }
      final res = await _api.dio.post('$base/$courseId/lessons/$lessonId/hand-in', data: form);
      return '${_map(res)['message'] ?? 'Handed in.'}';
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    } catch (e) {
      throw ApiException.from(e);
    }
  }

  // ── Q&A and reviews ────────────────────────────────────────────────────

  Future<List<CourseQaThread>> questions(int courseId, {int? lessonId, String filter = 'all'}) async {
    final r = await _get('/$courseId/questions', {if (lessonId != null) 'lesson_id': lessonId, 'filter': filter});
    return (r['questions'] as List? ?? const []).whereType<Map>().map((e) => CourseQaThread.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<String> ask(int courseId, String title, {String? body, int? lessonId}) async =>
      '${(await _post('/$courseId/questions', {'title': title, 'body': body, 'lesson_id': lessonId}))['message'] ?? 'Posted.'}';

  Future<String> reply(int questionId, String body) async =>
      '${(await _post('/questions/$questionId/answers', {'body': body}))['message'] ?? 'Posted.'}';

  Future<String> accept(int questionId, int answerId) async =>
      '${(await _post('/questions/$questionId/accept', {'answer_id': answerId}))['message'] ?? 'Saved.'}';

  Future<String> review(int courseId, int rating, String? body) async =>
      '${(await _post('/$courseId/review', {'rating': rating, 'body': body}))['message'] ?? 'Saved.'}';

  // ── Buying (a staff member paying for their own CPD course) ────────────

  Future<Map<String, dynamic>> quote(int courseId, String? coupon) => _post('/$courseId/checkout/quote', {'coupon': coupon});

  Future<(CourseCheckout?, String)> startCheckout(int courseId, String? coupon) async {
    final r = await _post('/$courseId/checkout', {'coupon': coupon});
    final c = r['checkout'] is Map ? CourseCheckout.fromJson(Map<String, dynamic>.from(r['checkout'] as Map)) : null;
    return (c, '${r['school'] ?? 'School'}');
  }

  Future<(String, String)> orderStatus(int orderId) async {
    final r = await _post('/orders/$orderId/status');
    return ('${r['status']}', '${r['message'] ?? ''}');
  }

  // ── PDFs ───────────────────────────────────────────────────────────────

  Future<Uint8List> certificatePdf(int courseId) => _bytes('$base/$courseId/certificate');

  Future<Uint8List> transcriptPdf() => _bytes('$base/transcript');

  /// A signed lesson file (absolute URL; the signature stands in for the token).
  Future<Uint8List> signedBytes(String url) => _bytes(url);
}
