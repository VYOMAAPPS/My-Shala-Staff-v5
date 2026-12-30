// lib/features/courses/presentation/course_providers.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/api_providers.dart';
import '../data/course_repository.dart';
import '../teach/teach_repository.dart';

final courseRepositoryProvider = Provider<CourseRepository>((ref) => CourseRepository(ref.watch(apiClientProvider)));

final teachRepositoryProvider = Provider<TeachRepository>((ref) => TeachRepository(ref.watch(apiClientProvider)));

/// Show "My Courses" (CPD)? The module is on, the login has courses.view and a
/// staff record — otherwise the endpoint answers 403 and the entry stays hidden.
/// Only a shortcut, never a gate (the Campus Wallet pattern).
final courseLearnAvailableProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    await ref.watch(courseRepositoryProvider).home();
    return true;
  } on ApiException {
    return false;
  }
});

/// Show "Teach courses"? The module is on and the login may build courses
/// (courses.manage_own / manage_all) — the teach endpoints' own gate.
final courseTeachAvailableProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    await ref.watch(teachRepositoryProvider).courses();
    return true;
  } on ApiException {
    return false;
  }
});
