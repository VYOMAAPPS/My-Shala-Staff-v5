import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/api/api_providers.dart';
import '../domain/campus_wallet_models.dart';

/// My Campus Wallet (Canteen & Cashless Campus P4) — `/staff/campus-wallet/*`.
///
/// Always the login's OWN wallet: the server resolves it from the token, so no
/// call carries a wallet or staff id. Failures come back as [ApiException];
/// a 422 carries the server's plain-English reason ("A wallet can hold up to …").
class CampusWalletRepository {
  final ApiClient _apiClient;
  CampusWalletRepository(this._apiClient);

  static const _base = '/staff/campus-wallet';

  Future<CampusWalletSummary> summary() async {
    try {
      final res = await _apiClient.dio.get(_base);
      return CampusWalletSummary.fromJson((res.data as Map).cast<String, dynamic>());
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    } catch (e) {
      throw ApiException.from(e);
    }
  }

  Future<List<WalletHistoryItem>> history({int page = 1}) async {
    try {
      final res = await _apiClient.dio.get('$_base/history', queryParameters: {'page': page});
      final list = ((res.data as Map)['data'] as List?) ?? const [];
      return list.map((e) => WalletHistoryItem.fromJson((e as Map).cast<String, dynamic>())).toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    } catch (e) {
      throw ApiException.from(e);
    }
  }

  /// Every change returns the server's message and the fresh summary.
  Future<(String, CampusWalletSummary)> _change(String path, Map<String, dynamic> data) async {
    try {
      final res = await _apiClient.dio.post('$_base$path', data: data);
      final map = (res.data as Map).cast<String, dynamic>();
      return ('${map['message'] ?? 'Saved.'}', CampusWalletSummary.fromJson(map));
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    } catch (e) {
      throw ApiException.from(e);
    }
  }

  Future<(String, CampusWalletSummary)> saveLimits({
    double? dailyLimit,
    double? txnLimit,
    double? lowBalanceAlert,
    required bool notifyPurchases,
  }) =>
      _change('/limits', {
        'daily_limit': dailyLimit,
        'txn_limit': txnLimit,
        'low_balance_alert': lowBalanceAlert,
        'notify_purchases': notifyPurchases,
      });

  Future<(String, CampusWalletSummary)> freeze() => _change('/freeze', const {});

  Future<(String, CampusWalletSummary)> unfreeze() => _change('/unfreeze', const {});

  Future<(String, CampusWalletSummary)> savePin({required String mode, String? pin, double? above}) =>
      _change('/pin', {'pin_mode': mode, 'pin': pin, 'pin_above': above});

  Future<TopupCheckout> startTopup(double amount) async {
    try {
      final res = await _apiClient.dio.post('$_base/topup', data: {'amount': amount});
      return TopupCheckout.fromJson(((res.data as Map)['checkout'] as Map).cast<String, dynamic>());
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    } catch (e) {
      throw ApiException.from(e);
    }
  }

  /// Ask the server to check the top-up with the gateway. Nothing about the
  /// payment itself is sent — the server looks up its own order.
  Future<TopupStatus> checkTopup(int topupId) async {
    try {
      final res = await _apiClient.dio.post('$_base/topup/status', data: {'topup_id': topupId});
      final map = (res.data as Map).cast<String, dynamic>();
      return TopupStatus('${map['status']}', '${map['message'] ?? ''}');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    } catch (e) {
      throw ApiException.from(e);
    }
  }
}

final campusWalletRepositoryProvider = Provider<CampusWalletRepository>((ref) {
  return CampusWalletRepository(ref.watch(apiClientProvider));
});
