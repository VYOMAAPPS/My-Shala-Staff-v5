// lib/features/courses/data/course_beat_queue.dart
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

/// One lesson's beats that could not be sent (no connection).
class QueuedBatch {
  final String learnerKey;
  final int courseId;
  final int lessonId;
  final String token;
  final List<Map<String, dynamic>> beats;

  QueuedBatch(this.learnerKey, this.courseId, this.lessonId, this.token, this.beats);

  String get id => '$learnerKey|$courseId|$lessonId|$token';

  Map<String, dynamic> toJson() => {'k': learnerKey, 'c': courseId, 'l': lessonId, 't': token, 'b': beats};

  static QueuedBatch fromJson(Map<String, dynamic> j) => QueuedBatch(
        '${j['k']}',
        (j['c'] as num).toInt(),
        (j['l'] as num).toInt(),
        '${j['t']}',
        (j['b'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
      );
}

/// Offline beats (plan §7.1, P4): when the phone has no connection the player
/// keeps counting honestly and stores each beat here with the PHONE's time.
/// They are sent in one batch when the connection is back; the server moves
/// them onto its own clock and accepts only plausible ones (not in the future,
/// not older than 7 days, after everything already credited, same player).
///
/// Stored as a small JSON file in the app's documents folder — no new plugin.
class CourseBeatQueue {
  CourseBeatQueue._();
  static final CourseBeatQueue instance = CourseBeatQueue._();

  /// The server takes at most 500 beats a batch; 480 × 15 s = 2 hours offline.
  static const maxBeatsPerLesson = 480;

  List<QueuedBatch>? _cache;

  static bool isOffline(DioException e) =>
      e.type == DioExceptionType.connectionError ||
      e.type == DioExceptionType.connectionTimeout ||
      e.type == DioExceptionType.sendTimeout ||
      e.type == DioExceptionType.receiveTimeout ||
      (e.type == DioExceptionType.unknown && e.error is SocketException);

  Future<File> _file() async => File('${(await getApplicationDocumentsDirectory()).path}/course_offline_beats.json');

  Future<List<QueuedBatch>> _load() async {
    if (_cache != null) return _cache!;
    try {
      final f = await _file();
      if (await f.exists()) {
        final raw = jsonDecode(await f.readAsString());
        _cache = (raw is List ? raw : const []).whereType<Map>().map((e) => QueuedBatch.fromJson(Map<String, dynamic>.from(e))).toList();
        return _cache!;
      }
    } catch (_) {
      // A damaged file must never stop learning — start again.
    }
    return _cache = [];
  }

  Future<void> _save() async {
    try {
      await (await _file()).writeAsString(jsonEncode(_cache!.map((b) => b.toJson()).toList()));
    } catch (_) {/* best effort */}
  }

  Future<void> add(String learnerKey, int courseId, int lessonId, String token, Map<String, dynamic> beat) async {
    final all = await _load();
    final id = '$learnerKey|$courseId|$lessonId|$token';
    var batch = all.where((b) => b.id == id).firstOrNull;
    if (batch == null) {
      batch = QueuedBatch(learnerKey, courseId, lessonId, token, []);
      all.add(batch);
    }
    if (batch.beats.length < maxBeatsPerLesson) {
      batch.beats.add(beat);
      await _save();
    }
  }

  Future<List<QueuedBatch>> batchesFor(String learnerKey) async =>
      (await _load()).where((b) => b.learnerKey == learnerKey && b.beats.isNotEmpty).toList();

  Future<int> pendingCount(String learnerKey) async =>
      (await batchesFor(learnerKey)).fold<int>(0, (n, b) => n + b.beats.length);

  Future<void> remove(QueuedBatch b) async {
    (await _load()).removeWhere((x) => x.id == b.id);
    await _save();
  }
}
