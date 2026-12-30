// lib/features/courses/presentation/course_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';

import '../../../core/config/app_colors.dart';
import '../../../core/api/api_exception.dart';
import '../../../shared/widgets/api_error_widget.dart';
import '../data/course_models.dart';
import '../data/course_repository.dart';
import 'course_payment.dart';
import 'course_qa_sheet.dart';
import 'course_widgets.dart';
import 'lesson_player_screen.dart';

/// The course page: progress (the school's numbers), the buy box or Enrol,
/// announcements, the curriculum with each lesson's lock and reason (from the
/// server), ratings, the certificate and Q&A.
class CourseDetailScreen extends StatefulWidget {
  const CourseDetailScreen({super.key, required this.courseId, required this.repository});
  final int courseId;
  final CourseRepository repository;

  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends State<CourseDetailScreen> {
  late Future<CourseDetail> _future;
  bool _busy = false;
  CoursePayment? _payment;

  CourseRepository get repo => widget.repository;

  @override
  void initState() {
    super.initState();
    _future = repo.course(widget.courseId);
  }

  @override
  void dispose() {
    _payment?.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() => _future = repo.course(widget.courseId));
    await _future;
  }

  Future<void> _run(Future<String> Function() fn) async {
    setState(() => _busy = true);
    try {
      final msg = await fn();
      if (mounted) courseSnack(context, msg);
      await _reload();
    } on ApiException catch (e) {
      if (mounted) courseSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openLesson(CourseDetail d, CourseLessonRow l) async {
    if (!l.isOpen) {
      courseSnack(context, l.reason ?? 'This lesson is locked.');
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => LessonPlayerScreen(repository: repo, courseId: widget.courseId, lessonId: l.id, courseTitle: d.card.title),
    ));
    if (mounted) _reload();
  }

  // ── Buying ─────────────────────────────────────────────────────────────

  Future<void> _buy(CourseDetail d) async {
    final coupon = await _couponSheet(d);
    if (coupon == null) return; // closed
    setState(() => _busy = true);
    try {
      final (checkout, school) = await repo.startCheckout(widget.courseId, coupon.isEmpty ? null : coupon);
      if (checkout == null) {
        // A coupon made it free — already enrolled on the server.
        if (mounted) courseSnack(context, 'The course is open.');
        await _reload();
        return;
      }
      _payment?.dispose();
      _payment = CoursePayment(onClosed: (_, message) => _confirm(checkout, message));
      final opened = _payment!.start(checkout, schoolName: school, description: 'Course: ${d.card.title}');
      if (!opened && mounted) {
        courseSnack(context, 'This payment method cannot be opened in the app. Please pay at the school office.', error: true);
      }
    } on ApiException catch (e) {
      if (mounted) courseSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The sheet's result is only a hint — the SERVER asks the gateway (pull).
  Future<void> _confirm(CourseCheckout c, String? sheetMessage) async {
    if (!mounted) return;
    setState(() => _busy = true);
    var status = 'pending';
    var message = sheetMessage ?? '';
    for (var i = 0; i < 4; i++) {
      try {
        (status, message) = await repo.orderStatus(c.orderId);
      } on ApiException catch (e) {
        message = e.message;
      }
      if (status != 'pending') break;
      await Future<void>.delayed(const Duration(seconds: 3));
    }
    if (!mounted) return;
    setState(() => _busy = false);
    courseSnack(context, message.isEmpty ? 'Payment not confirmed yet.' : message, error: status != 'paid');
    await _reload();
  }

  Future<String?> _couponSheet(CourseDetail d) {
    final ctrl = TextEditingController();
    final b = d.buy!;
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        Map<String, dynamic>? quote;
        String? err;
        return StatefulBuilder(builder: (ctx, setS) {
          return Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.card.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              _row('Price', '${quote?['list'] ?? b.price}'),
              if (quote?['discount'] != null) _row('Coupon', '− ${quote!['discount']}'),
              if ((quote?['charge'] ?? b.charge) != null) _row('Payment charge', '${quote?['charge'] ?? b.charge}'),
              const Divider(),
              _row('To pay', '${quote?['total'] ?? b.total}', bold: true),
              if (b.accessDays != null) Text('Access for ${b.accessDays} days.', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: ctrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(isDense: true, hintText: 'Coupon (optional)', errorText: err),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    try {
                      final q = await repo.quote(widget.courseId, ctrl.text.trim());
                      setS(() {
                        quote = q;
                        err = q['coupon_error'] as String?;
                      });
                    } on ApiException catch (e) {
                      setS(() => err = e.message);
                    }
                  },
                  child: const Text('Apply'),
                ),
              ]),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: err != null ? null : () => Navigator.pop(ctx, ctrl.text.trim()),
                  icon: const Icon(Icons.lock_outline),
                  label: Text('Pay ${quote?['total'] ?? b.total}'),
                ),
              ),
              const SizedBox(height: 4),
              Text('Paid to the school\'s own account. The course opens as soon as the school\'s gateway confirms the payment.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5)),
            ]),
          );
        });
      },
    );
  }

  Widget _row(String a, String b, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(a, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
          Text(b, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
        ]),
      );

  // ── Ratings ────────────────────────────────────────────────────────────

  Future<void> _rate(CourseDetail d) async {
    var stars = d.myRating ?? 0;
    final body = TextEditingController(text: d.myReview ?? '');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('How is this course?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  iconSize: 36,
                  onPressed: () => setS(() => stars = i),
                  icon: Icon(i <= stars ? Icons.star_rounded : Icons.star_outline_rounded, color: const Color(0xFFF59E0B)),
                ),
            ]),
            TextField(controller: body, maxLines: 3, maxLength: 2000, decoration: const InputDecoration(hintText: 'A few words for the instructor (optional)')),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: stars == 0 ? null : () => Navigator.pop(ctx, true), child: const Text('Save rating'))),
          ]),
        ),
      ),
    );
    if (ok == true) await _run(() => repo.review(widget.courseId, stars, body.text.trim().isEmpty ? null : body.text.trim()));
  }

  // ── UI ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Course')),
      body: FutureBuilder<CourseDetail>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done && !snap.hasData) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return ApiErrorWidget(error: snap.error!, onRetry: _reload);
          final d = snap.data!;
          return Stack(children: [
            RefreshIndicator(
              onRefresh: _reload,
              child: ListView(padding: EdgeInsets.zero, children: [
                CourseCover(url: d.card.coverUrl, height: 170),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (d.card.category != null) Text(d.card.category!.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.textSecondary, letterSpacing: .6)),
                    Text(d.card.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
                    if (d.card.subtitle != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(d.card.subtitle!, style: TextStyle(color: AppColors.textSecondary))),
                    const SizedBox(height: 8),
                    Wrap(spacing: 12, runSpacing: 4, children: [
                      if (d.card.instructors.isNotEmpty) _chip(Icons.person_outline, d.card.instructors.join(', ')),
                      _chip(Icons.play_circle_outline, '${d.lessons.length} lessons'),
                      if (d.minutes > 0) _chip(Icons.schedule, d.minutes >= 60 ? '${d.minutes ~/ 60} h ${d.minutes % 60} m' : '${d.minutes} min'),
                      _chip(Icons.signal_cellular_alt, d.card.level),
                      if (d.ratingAvg != null) _chip(Icons.star_rounded, '${d.ratingAvg} (${d.ratingCount})'),
                    ]),
                    const SizedBox(height: 14),
                    _actionBox(d),
                    if (d.announcements.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _title('From the instructor'),
                      for (final a in d.announcements)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12)),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(a.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                            if (a.ago != null) Text(a.ago!, style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                            const SizedBox(height: 4),
                            Text(a.body),
                          ]),
                        ),
                    ],
                    const SizedBox(height: 16),
                    _title('Course content'),
                    for (final s in d.curriculum) _section(d, s),
                    if (d.outcomes.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _title("What you'll learn"),
                      for (final o in d.outcomes)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Icon(Icons.check, size: 18, color: Color(0xFF16A34A)),
                            const SizedBox(width: 6),
                            Expanded(child: Text(o)),
                          ]),
                        ),
                    ],
                    if ((d.description ?? '').isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _title('About this course'),
                      HtmlWidget(d.description!),
                    ],
                    if (d.reviewsEnabled && (d.ratingCount > 0 || (d.card.enrolled && d.reviewBlocker == null))) ...[
                      const SizedBox(height: 16),
                      _reviews(d),
                    ],
                    const SizedBox(height: 40),
                  ]),
                ),
              ]),
            ),
            if (_busy) const Positioned.fill(child: ColoredBox(color: Color(0x33000000), child: Center(child: CircularProgressIndicator()))),
          ]);
        },
      ),
    );
  }

  Widget _actionBox(CourseDetail d) {
    final s = d.card.summary;
    final children = <Widget>[];
    if (s != null) {
      children.add(Row(children: [
        CourseProgressRing(pct: s.pct, size: 58),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CourseStatusPill(label: s.statusLabel, tone: s.statusTone),
            const SizedBox(height: 4),
            Text('${s.done} of ${s.total} lessons · ${s.time} spent', style: const TextStyle(fontWeight: FontWeight.w600)),
            if (s.lastActive != null) Text('Last studied ${s.lastActive}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            if (courseDueLine(s) != null) Text(courseDueLine(s)!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFFB45309))),
          ]),
        ),
      ]));
      if (s.message != null) children.add(Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.message!)));
      if (d.unmet.isNotEmpty && s.done > 0) {
        children.add(Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Still to do: ${d.unmet.take(3).join(' · ')}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
        ));
      }
      if (d.certificateStatus == 'issued' && d.certificateDownload) {
        children.add(Padding(
          padding: const EdgeInsets.only(top: 10),
          child: OutlinedButton.icon(
            onPressed: () => openCoursePdf(context, 'Certificate', 'certificate-${d.certificateNo}.pdf', () => repo.certificatePdf(widget.courseId)),
            icon: const Icon(Icons.workspace_premium_outlined),
            label: Text('Certificate ${d.certificateNo ?? ''}'),
          ),
        ));
      } else if (d.certificateStatus == 'pending_approval') {
        children.add(const Padding(padding: EdgeInsets.only(top: 8), child: Text('The certificate is waiting for the school\'s approval.')));
      }
      if (d.buy != null && d.buy!.renewal) children.add(_buyBox(d));
      if (d.nextLessonId != null) {
        final next = d.lessons.where((l) => l.id == d.nextLessonId).firstOrNull;
        children.add(Padding(
          padding: const EdgeInsets.only(top: 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: next == null ? null : () => _openLesson(d, next),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(s.isCompleted ? 'Review the course' : (s.done > 0 ? 'Continue learning' : 'Start the course')),
            ),
          ),
        ));
      }
      if (d.qaEnabled) {
        children.add(TextButton.icon(
          onPressed: () => showCourseQaSheet(context, repo: repo, courseId: widget.courseId),
          icon: const Icon(Icons.forum_outlined),
          label: const Text('Questions & answers'),
        ));
      }
    } else if (d.buy != null) {
      children.add(_buyBox(d));
    } else if (d.canEnrol) {
      children.addAll([
        const Text('Free', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(onPressed: () => _run(() => repo.enrol(widget.courseId)), icon: const Icon(Icons.person_add_alt), label: const Text('Enrol — it\'s free')),
        ),
        const SizedBox(height: 4),
        Text('Progress and time spent are shared with the school.', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
      ]);
    } else {
      children.add(const Text('Ask the school to enrol you in this course, or join with an invite code.'));
    }

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: AppColors.border)),
      child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children)),
    );
  }

  Widget _buyBox(CourseDetail d) {
    final b = d.buy!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (b.renewal) const Padding(padding: EdgeInsets.only(top: 10), child: Text('Access has ended. Buy again to continue.', style: TextStyle(fontWeight: FontWeight.w700))),
      Row(children: [
        Text(b.price, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
        if (b.compareAt != null) ...[
          const SizedBox(width: 8),
          Text(b.compareAt!, style: TextStyle(decoration: TextDecoration.lineThrough, color: AppColors.textSecondary)),
        ],
      ]),
      if (b.accessDays != null) Text('Access for ${b.accessDays} days', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
      const SizedBox(height: 8),
      if (b.blocker != null && !b.renewal)
        Text(b.blocker!)
      else if (!b.online)
        Text(b.offlineNote ?? 'Pay at the school office.')
      else if (!b.canPay)
        const Text('Ask your parent to buy this course.')
      else
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(onPressed: _busy ? null : () => _buy(d), icon: const Icon(Icons.shopping_cart_outlined), label: Text('Buy · ${b.total}')),
        ),
      if (b.pendingOrderId != null)
        TextButton(
          onPressed: () async {
            setState(() => _busy = true);
            try {
              final (status, msg) = await repo.orderStatus(b.pendingOrderId!);
              if (mounted) courseSnack(context, msg, error: status != 'paid');
              await _reload();
            } on ApiException catch (e) {
              if (mounted) courseSnack(context, e.message, error: true);
            } finally {
              if (mounted) setState(() => _busy = false);
            }
          },
          child: const Text('Already paid? Check the payment'),
        ),
    ]);
  }

  Widget _section(CourseDetail d, CourseSectionRow s) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: AppColors.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
          child: Text(s.title, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        for (final l in s.lessons)
          ListTile(
            dense: true,
            onTap: () => _openLesson(d, l),
            leading: l.isOpen
                ? Icon(l.isDone ? Icons.check_circle : courseLessonIcon(l.type), color: l.isDone ? AppColors.success : AppColors.primary)
                : Icon(l.state == 'locked_drip' ? Icons.schedule : Icons.lock_outline, color: AppColors.textHint),
            title: Text(l.title, style: TextStyle(color: l.isOpen ? null : AppColors.textSecondary, fontWeight: FontWeight.w600)),
            subtitle: Text([
              l.typeLabel,
              if (l.duration != null) l.duration!,
              if (!l.required) 'Optional',
              if (l.isPreview && !d.card.enrolled) 'Free preview',
              if (!l.isOpen && l.reason != null && (d.card.enrolled || l.state != 'locked_enrol')) l.reason!,
            ].join(' · ')),
          ),
      ]),
    );
  }

  Widget _reviews(CourseDetail d) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: _title('Ratings')),
        if (d.card.enrolled && d.reviewBlocker == null) TextButton(onPressed: () => _rate(d), child: Text(d.myRating == null ? 'Rate' : 'Change my rating')),
      ]),
      if (d.ratingAvg != null)
        Row(children: [
          Text('${d.ratingAvg}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22)),
          const SizedBox(width: 6),
          ..._stars(d.ratingAvg!.round()),
          Text('  (${d.ratingCount})', style: TextStyle(color: AppColors.textSecondary)),
        ]),
      if (d.myReviewReply != null)
        Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: const Color(0xFFEEF2FF), borderRadius: BorderRadius.circular(10)),
          child: Text('Instructor: ${d.myReviewReply}'),
        ),
      for (final r in d.reviews)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [..._stars(r.rating, size: 14), const SizedBox(width: 6), Text('${r.author}${r.ago != null ? ' · ${r.ago}' : ''}', style: TextStyle(fontSize: 12, color: AppColors.textSecondary))]),
            if (r.body != null) Text(r.body!),
            if (r.reply != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text('Instructor: ${r.reply}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5))),
          ]),
        ),
    ]);
  }

  List<Widget> _stars(int n, {double size = 18}) =>
      [for (var i = 1; i <= 5; i++) Icon(i <= n ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: const Color(0xFFF59E0B))];

  Widget _title(String t) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)));

  Widget _chip(IconData i, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(i, size: 15, color: AppColors.textSecondary),
        const SizedBox(width: 3),
        Text(t, style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
      ]);
}
