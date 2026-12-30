import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../data/campus_wallet_repository.dart';
import '../domain/campus_wallet_models.dart';

/// The wallet screen's summary (balance, limits, what may be changed).
final campusWalletSummaryProvider = FutureProvider.autoDispose<CampusWalletSummary>((ref) {
  return ref.watch(campusWalletRepositoryProvider).summary();
});

/// The first page of the statement.
final campusWalletHistoryProvider = FutureProvider.autoDispose<List<WalletHistoryItem>>((ref) {
  return ref.watch(campusWalletRepositoryProvider).history();
});

/// Whether to show the "My Wallet" tile: the canteen module is on for the
/// school (else 403 module_disabled) and this login has a staff record (else
/// 404 no_staff_record). Any other failure also hides the tile — it is only a
/// shortcut, never a gate.
final campusWalletAvailableProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    await ref.watch(campusWalletRepositoryProvider).summary();
    return true;
  } on ApiException {
    return false;
  }
});
