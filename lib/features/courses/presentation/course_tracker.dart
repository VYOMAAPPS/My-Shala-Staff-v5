// lib/features/courses/presentation/course_tracker.dart
import 'dart:async';

import 'package:dio/dio.dart';

import '../data/course_beat_queue.dart';
import '../data/course_repository.dart';

/// The app side of honest-time tracking (plan §7.1) — the same rules as the web
/// player, and the server re-checks every beat anyway:
///
///  * a second counts only while the app is in the foreground AND either media
///    is playing, or the learner touched / scrolled the screen in the last 2 min;
///  * a beat goes every 15 s with the seconds counted since the last one and,
///    for media, the span actually played (a seek closes the span and starts a
///    new one, so skipping ahead never "plays" anything);
///  * no connection → the beat is stored with the phone's time (CourseBeatQueue)
///    and sent later in one batch. Queued beats are always sent BEFORE the next
///    live beat: a live beat moves the server's "credited until" mark past them;
///  * another device claimed the course → counting stops until the learner
///    taps "Learn here" (a new token).
class CourseTracker {
  CourseTracker({
    required this.repo,
    required this.courseId,
    required this.lessonId,
    required this.token,
    required this.isMedia,
    required this.initialActiveSeconds,
    this.onBeat,
    this.onTakenOver,
    this.onLocked,
    this.onOffline,
  });

  final CourseRepository repo;
  final int courseId;
  final int lessonId;
  final bool isMedia;
  final int initialActiveSeconds;
  String token;

  /// Called with the server's answer to a beat (coverage, completed_now, summary…).
  final void Function(Map<String, dynamic> result)? onBeat;
  final void Function()? onTakenOver;
  final void Function(String reason)? onLocked;

  /// Called with the number of beats now waiting for a connection (0 = all sent).
  final void Function(int waiting)? onOffline;

  static const beatEvery = Duration(seconds: 15);
  static const idleAfter = Duration(minutes: 2);

  Timer? _second;
  Timer? _beat;
  bool _foreground = true;
  bool _sending = false;
  bool takenOver = false;
  bool stopped = false;
  DateTime _lastInteract = DateTime.now();

  int _active = 0; // seconds since the last beat
  int activeHere = 0; // seconds on this screen (read-time countdown)
  int scroll = 0;
  int _queued = 0;

  // Media state from the player page's ticks.
  double _position = 0;
  double _duration = 0;
  double _rate = 1;
  bool _playing = false;
  double? _spanFrom;
  double? _lastT;

  int get activeSeconds => initialActiveSeconds + activeHere;
  double get position => _position;
  bool get playing => _playing;

  void start() {
    _second = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _beat = Timer.periodic(beatEvery, (_) => send());
  }

  /// The learner touched or scrolled the screen.
  void interact() => _lastInteract = DateTime.now();

  void setForeground(bool on) {
    _foreground = on;
    if (!on) send(); // hand in what we have before the OS may suspend us
  }

  void _tick() {
    if (stopped || takenOver || !_foreground) return;
    final counting = isMedia ? _playing : DateTime.now().difference(_lastInteract) < idleAfter;
    if (counting) {
      _active++;
      activeHere++;
    }
  }

  /// One tick from the media page: {t, d, rate, playing}.
  void mediaTick(double t, double d, double rate, bool playing) {
    _duration = d;
    _rate = rate <= 0 ? 1 : rate;
    _position = t;
    final last = _lastT;
    if (playing) {
      if (_spanFrom == null) {
        _spanFrom = last ?? t;
      } else if (last != null && (t < last - 0.5 || t - last > 2.5 * (_rate < 1 ? 1 : _rate) + 0.5)) {
        // A seek: hand in the span played so far, start a new one here.
        send();
        _spanFrom = t;
      }
    } else if (last != null && (t - last).abs() > 1.5) {
      // Seek while paused.
      send();
      _spanFrom = null;
    }
    _playing = playing;
    _lastT = t;
  }

  Map<String, dynamic>? _takeBeat() {
    final from = _spanFrom;
    final to = _lastT;
    final hasSpan = isMedia && from != null && to != null && to > from;
    if (_active == 0 && !hasSpan) return null;
    final beat = <String, dynamic>{
      'token': token,
      'active': _active,
      if (isMedia) 'position': _position,
      if (isMedia && _duration > 0) 'duration': _duration,
      if (isMedia) 'rate': _rate,
      if (hasSpan) 'from': from,
      if (hasSpan) 'to': to,
      if (!isMedia && scroll > 0) 'scroll': scroll,
    };
    _active = 0;
    _spanFrom = _playing ? to : null;
    return beat;
  }

  /// Send what has been counted. Safe to call any time; one request at a time.
  Future<void> send() async {
    if (stopped || takenOver || _sending) return;
    final beat = _takeBeat();
    if (beat == null) return;
    _sending = true;
    try {
      // Older offline beats first — once a live beat is credited they would be refused.
      if (_queued > 0 || await CourseBeatQueue.instance.pendingCount(repo.learnerKey) > 0) {
        await repo.flushQueued();
        _queued = await CourseBeatQueue.instance.pendingCount(repo.learnerKey);
        if (_queued > 0) {
          await _queue(beat);
          return;
        }
        onOffline?.call(0);
      }
      final r = await repo.beatRaw(courseId, lessonId, beat);
      onBeat?.call(r);
    } on DioException catch (e) {
      if (CourseBeatQueue.isOffline(e)) {
        await _queue(beat);
      } else if (e.response?.statusCode == 409) {
        final data = e.response?.data;
        if (data is Map && data['taken_over'] == true) {
          takenOver = true;
          onTakenOver?.call();
        } else {
          stopped = true;
          onLocked?.call(data is Map ? '${data['reason'] ?? data['message'] ?? 'This lesson is locked.'}' : 'This lesson is locked.');
        }
      }
      // Anything else (500, validation): drop this beat — the next one carries on.
    } catch (_) {
      // Never let tracking break the lesson.
    } finally {
      _sending = false;
    }
  }

  Future<void> _queue(Map<String, dynamic> beat) async {
    await CourseBeatQueue.instance.add(repo.learnerKey, courseId, lessonId, token,
        {...beat..remove('token'), 'at': DateTime.now().millisecondsSinceEpoch ~/ 1000});
    _queued = await CourseBeatQueue.instance.pendingCount(repo.learnerKey);
    onOffline?.call(_queued);
  }

  /// "Learn here": this device becomes the one that counts.
  Future<void> claim() async {
    final t = await repo.claim(courseId);
    if (t != null) {
      token = t;
      takenOver = false;
      _active = 0;
      _spanFrom = null;
    }
  }

  Future<void> dispose() async {
    _second?.cancel();
    _beat?.cancel();
    await send();
    stopped = true;
  }
}
