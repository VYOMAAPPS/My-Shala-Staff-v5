// lib/features/courses/data/course_models.dart
//
// Online Courses (P4) — the shapes served by /parent/courses/* (and the staff
// app's /staff/courses/*). Pure data: every lock, number and price is decided
// on the server (CourseAccessService / CourseMetrics / CourseCheckoutService);
// the app only shows `state`, `reason`, `summary` and `buy` as given.

Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(dynamic v) =>
    (v is List ? v : const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
int _int(dynamic v, [int d = 0]) => v is num ? v.toInt() : int.tryParse('$v') ?? d;
int? _intOrNull(dynamic v) => v == null ? null : (v is num ? v.toInt() : int.tryParse('$v'));
double _dbl(dynamic v, [double d = 0]) => v is num ? v.toDouble() : double.tryParse('$v') ?? d;
String? _str(dynamic v) => v == null ? null : '$v';

/// The progress block (CourseLearnerView::summary) — identical to what the school sees.
class CourseSummary {
  final double pct;
  final int done;
  final int total;
  final String time;
  final String status;
  final String statusLabel;
  final String statusTone;
  final String? message;
  final String? lastActive;
  final String? completedAt;
  final String? dueDate;
  final int? dueDays;
  final bool dueRequired;

  CourseSummary.fromJson(Map<String, dynamic> j)
      : pct = _dbl(j['pct']),
        done = _int(j['done']),
        total = _int(j['total']),
        time = '${j['time'] ?? ''}',
        status = '${j['status'] ?? 'not_started'}',
        statusLabel = '${j['status_label'] ?? ''}',
        statusTone = '${j['status_tone'] ?? ''}',
        message = _str(j['message']),
        lastActive = _str(j['last_active']),
        completedAt = _str(j['completed_at']),
        dueDate = _str(_map(j['due'])['date']),
        dueDays = _intOrNull(_map(j['due'])['days']),
        dueRequired = _map(j['due'])['required'] == true;

  bool get isCompleted => status == 'completed';
}

class CourseCard {
  final int id;
  final String title;
  final String? subtitle;
  final String? coverUrl;
  final String? category;
  final String level;
  final int lessons;
  final List<String> instructors;
  final bool isFree;
  final String? price;
  final String? compareAt;
  final double? cpdHours;
  final double? ratingAvg;
  final int ratingCount;
  final bool enrolled;
  final CourseSummary? summary;
  final String? certificateNo;
  final int? continueLessonId;

  CourseCard.fromJson(Map<String, dynamic> j)
      : id = _int(j['id']),
        title = '${j['title'] ?? ''}',
        subtitle = _str(j['subtitle']),
        coverUrl = _str(j['cover_url']),
        category = _str(j['category']),
        level = '${j['level'] ?? ''}',
        lessons = _int(j['lessons']),
        instructors = (j['instructors'] as List? ?? const []).map((e) => '$e').toList(),
        isFree = j['is_free'] != false,
        price = _str(j['price']),
        compareAt = _str(j['compare_at']),
        cpdHours = j['cpd_hours'] == null ? null : _dbl(j['cpd_hours']),
        ratingAvg = _map(j['rating'])['avg'] == null ? null : _dbl(_map(j['rating'])['avg']),
        ratingCount = _int(_map(j['rating'])['count']),
        enrolled = j['enrolled'] == true,
        summary = j['summary'] is Map ? CourseSummary.fromJson(_map(j['summary'])) : null,
        certificateNo = _str(_map(j['certificate'])['no']),
        continueLessonId = _intOrNull(j['lesson_id']);
}

class CourseCertificateItem {
  final int courseId;
  final String title;
  final String no;
  final String kind;
  final String? issuedOn;

  CourseCertificateItem.fromJson(Map<String, dynamic> j)
      : courseId = _int(j['course_id']),
        title = '${j['title'] ?? ''}',
        no = '${j['no'] ?? ''}',
        kind = '${j['kind'] ?? 'completion'}',
        issuedOn = _str(j['issued_on']);
}

class CourseHome {
  final bool canPay;
  final bool selfEnrol;
  final List<CourseCard> inProgress;
  final List<CourseCard> completed;
  final List<CourseCard> expired;
  final CourseCard? continueCard;
  final List<({String day, int minutes})> week;
  final int streak;
  final String totalTime;
  final List<CourseCard> browse;
  final List<CourseCertificateItem> certificates;

  CourseHome.fromJson(Map<String, dynamic> j)
      : canPay = j['can_pay'] == true,
        selfEnrol = j['self_enrol'] != false,
        inProgress = _list(j['in_progress']).map(CourseCard.fromJson).toList(),
        completed = _list(j['completed']).map(CourseCard.fromJson).toList(),
        expired = _list(j['expired']).map(CourseCard.fromJson).toList(),
        continueCard = j['continue'] is Map ? CourseCard.fromJson(_map(j['continue'])) : null,
        week = _list(j['week']).map((d) => (day: '${d['day'] ?? ''}', minutes: _int(d['minutes']))).toList(),
        streak = _int(j['streak']),
        totalTime = '${j['total_time'] ?? ''}',
        browse = _list(j['browse']).map(CourseCard.fromJson).toList(),
        certificates = _list(j['certificates']).map(CourseCertificateItem.fromJson).toList();
}

class CourseLessonRow {
  final int id;
  final String title;
  final String type;
  final String typeLabel;
  final String? duration;
  final bool isPreview;
  final bool required;
  final String state; // open | locked_* | expired | unavailable
  final String? reason;
  final String status; // not_started | in_progress | completed
  final double coverage;

  CourseLessonRow.fromJson(Map<String, dynamic> j)
      : id = _int(j['id']),
        title = '${j['title'] ?? ''}',
        type = '${j['type'] ?? ''}',
        typeLabel = '${j['type_label'] ?? ''}',
        duration = _str(j['duration']),
        isPreview = j['is_preview'] == true,
        required = j['required'] != false,
        state = '${j['state'] ?? 'open'}',
        reason = _str(j['reason']),
        status = '${j['status'] ?? 'not_started'}',
        coverage = _dbl(j['coverage']);

  bool get isOpen => state == 'open';
  bool get isDone => status == 'completed';
}

class CourseSectionRow {
  final int id;
  final String title;
  final String? summary;
  final List<CourseLessonRow> lessons;

  CourseSectionRow.fromJson(Map<String, dynamic> j)
      : id = _int(j['id']),
        title = '${j['title'] ?? ''}',
        summary = _str(j['summary']),
        lessons = _list(j['lessons']).map(CourseLessonRow.fromJson).toList();
}

class CourseBuy {
  final String price;
  final String? compareAt;
  final String? charge;
  final String total;
  final int? accessDays;
  final String? blocker;
  final bool online;
  final String? offlineNote;
  final bool canPay;
  final bool renewal;
  final int? pendingOrderId;

  CourseBuy.fromJson(Map<String, dynamic> j)
      : price = '${j['price'] ?? ''}',
        compareAt = _str(j['compare_at']),
        charge = _str(j['charge']),
        total = '${j['total'] ?? ''}',
        accessDays = _intOrNull(j['access_days']),
        blocker = _str(j['blocker']),
        online = j['online'] == true,
        offlineNote = _str(j['offline_note']),
        canPay = j['can_pay'] == true,
        renewal = j['renewal'] == true,
        pendingOrderId = _intOrNull(_map(j['pending_order'])['id']);
}

class CourseReviewItem {
  final String author;
  final int rating;
  final String? body;
  final String? reply;
  final String? ago;

  CourseReviewItem.fromJson(Map<String, dynamic> j)
      : author = '${j['author'] ?? ''}',
        rating = _int(j['rating']),
        body = _str(j['body']),
        reply = _str(j['reply']),
        ago = _str(j['ago']);
}

class CourseAnnouncementItem {
  final int id;
  final String title;
  final String body;
  final String? ago;
  final String? author;

  CourseAnnouncementItem.fromJson(Map<String, dynamic> j)
      : id = _int(j['id']),
        title = '${j['title'] ?? ''}',
        body = '${j['body'] ?? ''}',
        ago = _str(j['ago']),
        author = _str(j['author']);
}

class CourseDetail {
  final CourseCard card;
  final String? description;
  final List<String> outcomes;
  final List<String> requirements;
  final int minutes;
  final List<CourseSectionRow> curriculum;
  final int? nextLessonId;
  final bool canEnrol;
  final CourseBuy? buy;
  final List<String> unmet;
  final String? certificateStatus;
  final String? certificateNo;
  final bool certificateDownload;
  final List<CourseAnnouncementItem> announcements;
  final bool reviewsEnabled;
  final double? ratingAvg;
  final int ratingCount;
  final List<CourseReviewItem> reviews;
  final int? myRating;
  final String? myReview;
  final String? myReviewReply;
  final String? reviewBlocker;
  final bool qaEnabled;

  CourseDetail.fromJson(Map<String, dynamic> j)
      : card = CourseCard.fromJson(_map(j['course'])),
        description = _str(_map(j['course'])['description']),
        outcomes = (_map(j['course'])['outcomes'] as List? ?? const []).map((e) => '$e').toList(),
        requirements = (_map(j['course'])['requirements'] as List? ?? const []).map((e) => '$e').toList(),
        minutes = _int(_map(j['course'])['minutes']),
        curriculum = _list(j['curriculum']).map(CourseSectionRow.fromJson).toList(),
        nextLessonId = _intOrNull(j['next_lesson_id']),
        canEnrol = j['can_enrol'] == true,
        buy = j['buy'] is Map ? CourseBuy.fromJson(_map(j['buy'])) : null,
        unmet = (j['unmet'] as List? ?? const []).map((e) => '$e').toList(),
        certificateStatus = _str(_map(j['certificate'])['status']),
        certificateNo = _str(_map(j['certificate'])['no']),
        certificateDownload = _map(j['certificate'])['can_download'] == true,
        announcements = _list(j['announcements']).map(CourseAnnouncementItem.fromJson).toList(),
        reviewsEnabled = _map(j['reviews'])['enabled'] == true,
        ratingAvg = _map(_map(j['reviews'])['summary'])['avg'] == null ? null : _dbl(_map(_map(j['reviews'])['summary'])['avg']),
        ratingCount = _int(_map(_map(j['reviews'])['summary'])['count']),
        reviews = _list(_map(j['reviews'])['list']).map(CourseReviewItem.fromJson).toList(),
        myRating = _intOrNull(_map(_map(j['reviews'])['mine'])['rating']),
        myReview = _str(_map(_map(j['reviews'])['mine'])['body']),
        myReviewReply = _str(_map(_map(j['reviews'])['mine'])['reply']),
        reviewBlocker = _str(_map(j['reviews'])['blocker']),
        qaEnabled = j['qa_enabled'] == true;

  List<CourseLessonRow> get lessons => [for (final s in curriculum) ...s.lessons];
}

/// One open lesson (GET …/lessons/{id}).
class CourseLessonOpen {
  final int id;
  final int courseId;
  final String title;
  final String type;
  final String typeLabel;
  final int? durationSeconds;
  final bool tracked;
  final Map<String, dynamic> payload;
  final String? mediaUrl;
  final String? playerUrl;
  final List<({int id, String name, int size, String url})> resources;
  final String? token;
  final String progressStatus;
  final int position;
  final int maxPosition;
  final double coverage;
  final int activeSeconds;
  final double? threshold;
  final int? minRead;
  final bool noSkip;
  final String watermark;
  final CourseSummary? summary;
  final ({int id, String title, String state})? prev;
  final ({int id, String title, String state})? next;
  final Map<String, dynamic>? quiz;
  final Map<String, dynamic>? assignment;

  CourseLessonOpen.fromJson(Map<String, dynamic> j)
      : id = _int(_map(j['lesson'])['id']),
        courseId = _int(_map(j['lesson'])['course_id']),
        title = '${_map(j['lesson'])['title'] ?? ''}',
        type = '${_map(j['lesson'])['type'] ?? ''}',
        typeLabel = '${_map(j['lesson'])['type_label'] ?? ''}',
        durationSeconds = _intOrNull(_map(j['lesson'])['duration_seconds']),
        tracked = _map(j['lesson'])['tracked'] == true,
        payload = _map(_map(j['lesson'])['payload']),
        mediaUrl = _str(_map(j['lesson'])['media_url']),
        playerUrl = _str(_map(j['lesson'])['player_url']),
        resources = _list(_map(j['lesson'])['resources'])
            .map((r) => (id: _int(r['id']), name: '${r['name'] ?? 'file'}', size: _int(r['size']), url: '${r['url'] ?? ''}'))
            .toList(),
        token = _str(j['token']),
        progressStatus = '${_map(j['progress'])['status'] ?? 'not_started'}',
        position = _int(_map(j['progress'])['position']),
        maxPosition = _int(_map(j['progress'])['max_position']),
        coverage = _dbl(_map(j['progress'])['coverage']),
        activeSeconds = _int(_map(j['progress'])['active_seconds']),
        threshold = j['threshold'] == null ? null : _dbl(j['threshold']),
        minRead = _intOrNull(j['min_read']),
        noSkip = j['no_skip'] == true,
        watermark = '${j['watermark'] ?? ''}',
        summary = j['summary'] is Map ? CourseSummary.fromJson(_map(j['summary'])) : null,
        prev = j['prev'] is Map ? (id: _int(j['prev']['id']), title: '${j['prev']['title']}', state: '${j['prev']['state']}') : null,
        next = j['next'] is Map ? (id: _int(j['next']['id']), title: '${j['next']['title']}', state: '${j['next']['state']}') : null,
        quiz = j['quiz'] is Map ? _map(j['quiz']) : null,
        assignment = j['assignment'] is Map ? _map(j['assignment']) : null;

  bool get isMedia => type == 'video' || type == 'audio';
  bool get isDone => progressStatus == 'completed';

  /// Notes / PDF / embed / live complete with "Mark complete" after the minimum time.
  bool get needsMarkComplete => const {'article', 'document', 'embed', 'live'}.contains(type);
}

class CourseQaAnswer {
  final int id;
  final String author;
  final bool byInstructor;
  final String body;
  final bool accepted;
  final bool mine;
  final String? ago;

  CourseQaAnswer.fromJson(Map<String, dynamic> j)
      : id = _int(j['id']),
        author = '${j['author'] ?? ''}',
        byInstructor = j['by_instructor'] == true,
        body = '${j['body'] ?? ''}',
        accepted = j['accepted'] == true,
        mine = j['mine'] == true,
        ago = _str(j['ago']);
}

class CourseQaThread {
  final int id;
  final String title;
  final String? body;
  final String author;
  final String? lesson;
  final bool mine;
  final String status;
  final bool canAccept;
  final String? ago;
  final List<CourseQaAnswer> answers;

  CourseQaThread.fromJson(Map<String, dynamic> j)
      : id = _int(j['id']),
        title = '${j['title'] ?? ''}',
        body = _str(j['body']),
        author = '${j['author'] ?? ''}',
        lesson = _str(j['lesson']),
        mine = j['mine'] == true,
        status = '${j['status'] ?? 'open'}',
        canAccept = j['can_accept'] == true,
        ago = _str(j['asked_ago']),
        answers = _list(j['answers']).map(CourseQaAnswer.fromJson).toList();

  bool get answered => status == 'answered';
}

/// What the native payment sheet needs (CourseCheckoutService::start → checkout).
class CourseCheckout {
  final int orderId;
  final String orderNo;
  final String gateway;
  final String gatewayOrderId;
  final int amountMinor;
  final String currency;
  final String? keyId;
  final String? paymentSessionId;
  final bool isProduction;

  CourseCheckout.fromJson(Map<String, dynamic> j)
      : orderId = _int(j['order_id']),
        orderNo = '${j['order_no'] ?? ''}',
        gateway = '${j['gateway'] ?? ''}',
        gatewayOrderId = '${j['gateway_order_id'] ?? ''}',
        amountMinor = _int(j['amount_minor']),
        currency = '${j['currency'] ?? 'INR'}',
        keyId = _str(j['key_id']),
        paymentSessionId = _str(j['payment_session_id']),
        isProduction = j['is_production'] == true;
}
