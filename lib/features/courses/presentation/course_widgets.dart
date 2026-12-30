// lib/features/courses/presentation/course_widgets.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/config/app_colors.dart';
import '../data/course_models.dart';

/// The server's tone ("is-green", "is-red", …) → a colour pair. The status itself
/// and its label always come from the server (CourseMetrics), never from here.
({Color bg, Color fg}) courseTone(String tone) {
  switch (tone) {
    case 'is-green':
      return (bg: const Color(0xFFDCFCE7), fg: const Color(0xFF166534));
    case 'is-red':
      return (bg: const Color(0xFFFEE2E2), fg: const Color(0xFF991B1B));
    case 'is-amber':
      return (bg: const Color(0xFFFEF3C7), fg: const Color(0xFF92400E));
    case 'is-blue':
      return (bg: const Color(0xFFDBEAFE), fg: const Color(0xFF1E40AF));
    case 'is-violet':
      return (bg: const Color(0xFFEDE9FE), fg: const Color(0xFF5B21B6));
    default:
      return (bg: const Color(0xFFF1F5F9), fg: const Color(0xFF475569));
  }
}

class CourseStatusPill extends StatelessWidget {
  const CourseStatusPill({super.key, required this.label, required this.tone});
  final String label;
  final String tone;

  @override
  Widget build(BuildContext context) {
    final c = courseTone(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(99)),
      child: Text(label, style: TextStyle(color: c.fg, fontSize: 11.5, fontWeight: FontWeight.w700)),
    );
  }
}

class CourseProgressRing extends StatelessWidget {
  const CourseProgressRing({super.key, required this.pct, this.size = 54});
  final double pct;
  final double size;

  @override
  Widget build(BuildContext context) {
    final done = pct >= 100;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        CustomPaint(size: Size.square(size), painter: _RingPainter(math.min(100, pct) / 100, done ? AppColors.success : AppColors.primary)),
        Text('${pct.floor()}%', style: TextStyle(fontWeight: FontWeight.w800, fontSize: size * .24, color: AppColors.textPrimary)),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color);
  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * .11;
    final rect = Offset.zero & size;
    final bg = Paint()
      ..color = const Color(0xFFE8EDF5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final fg = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(rect.deflate(stroke / 2), 0, math.pi * 2, false, bg);
    canvas.drawArc(rect.deflate(stroke / 2), -math.pi / 2, math.pi * 2 * value, false, fg);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.value != value || old.color != color;
}

class CourseProgressBar extends StatelessWidget {
  const CourseProgressBar({super.key, required this.pct});
  final double pct;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: math.min(100, pct) / 100,
            minHeight: 7,
            backgroundColor: const Color(0xFFE8EDF5),
            color: pct >= 100 ? AppColors.success : AppColors.primary,
          ),
        ),
      ),
      const SizedBox(width: 8),
      Text('${pct.floor()}%', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
    ]);
  }
}

class CourseCover extends StatelessWidget {
  const CourseCover({super.key, required this.url, this.height = 120});
  final String? url;
  final double height;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      height: height,
      color: const Color(0xFFEEF2FF),
      alignment: Alignment.center,
      child: Icon(Icons.laptop_chromebook_outlined, size: height * .35, color: AppColors.primary.withValues(alpha: .5)),
    );
    if (url == null || url!.isEmpty) return placeholder;
    return Image.network(url!, height: height, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder);
  }
}

/// One-line due / completion note under a course.
String? courseDueLine(CourseSummary s) {
  if (s.isCompleted) return s.completedAt != null ? 'Completed ${s.completedAt}' : 'Completed';
  final d = s.dueDays;
  if (d == null) return null;
  if (d < 0) return 'Was due ${s.dueDate}';
  if (d == 0) return 'Due today';
  return 'Due in $d ${d == 1 ? 'day' : 'days'}';
}

IconData courseLessonIcon(String type) {
  switch (type) {
    case 'video':
      return Icons.play_circle_outline;
    case 'audio':
      return Icons.headphones_outlined;
    case 'document':
      return Icons.picture_as_pdf_outlined;
    case 'quiz':
      return Icons.quiz_outlined;
    case 'assignment':
      return Icons.assignment_outlined;
    case 'embed':
      return Icons.extension_outlined;
    case 'live':
      return Icons.videocam_outlined;
    default:
      return Icons.article_outlined;
  }
}

void openCoursePdf(BuildContext context, String title, String fileName, Future<Uint8List> Function() loader) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => _CoursePdfScreen(title: title, fileName: fileName, loader: loader)));
}

/// A certificate / transcript / lesson PDF with a Share button.
class _CoursePdfScreen extends StatefulWidget {
  const _CoursePdfScreen({required this.title, required this.fileName, required this.loader});
  final String title;
  final String fileName;
  final Future<Uint8List> Function() loader;

  @override
  State<_CoursePdfScreen> createState() => _CoursePdfScreenState();
}

class _CoursePdfScreenState extends State<_CoursePdfScreen> {
  late final Future<Uint8List> _bytes = widget.loader();

  Future<void> _share(Uint8List data) async {
    try {
      final file = File('${(await getTemporaryDirectory()).path}/${widget.fileName}');
      await file.writeAsBytes(data, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: widget.title));
    } catch (_) {
      if (mounted) courseSnack(context, 'Could not share the file.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _bytes,
      builder: (context, snap) => Scaffold(
        appBar: AppBar(title: Text(widget.title), actions: [
          if (snap.hasData) IconButton(tooltip: 'Share', icon: const Icon(Icons.share_outlined), onPressed: () => _share(snap.data!)),
        ]),
        body: snap.connectionState != ConnectionState.done
            ? const Center(child: CircularProgressIndicator())
            : snap.hasError
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(ApiException.from(snap.error!).message, textAlign: TextAlign.center)))
                : SfPdfViewer.memory(snap.data!),
      ),
    );
  }
}

/// Empty list state.
class CourseEmpty extends StatelessWidget {
  const CourseEmpty({super.key, required this.title, required this.message, required this.icon});
  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Column(children: [
        Icon(icon, size: 56, color: AppColors.textHint),
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 4),
        Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
      ]);
}

void courseSnack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: error ? Colors.red.shade700 : null));
}
