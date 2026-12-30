import 'package:flutter_test/flutter_test.dart';
import 'package:school_erp_staff_app/features/campus_wallet/domain/campus_wallet_models.dart';

/// The staff app reads `/staff/campus-wallet` as the server sends it
/// (App\Services\Canteen\StaffWalletView::summary). Pinned so a renamed key
/// shows up here, not as a blank wallet on a phone.
void main() {
  test('summary parses the server payload, can.* drives what is shown', () {
    final s = CampusWalletSummary.fromJson({
      'wallet': {
        'id': 7, 'balance': '220.50', 'status': 'frozen', 'status_label': 'Frozen', 'frozen_reason': 'ID card lost',
        'spent_today': 80, 'daily_left': 20, 'limits': {'daily': 100, 'per_bill': null, 'school_daily': 500, 'school_per_bill': null},
        'low_balance_alert': 50, 'notify_purchases': true, 'pin_mode': 'above_amount', 'pin_above': 150,
      },
      'holder': {'id': 3, 'name': 'Asha Rao', 'designation': 'Teacher', 'photo_url': null},
      'currency': '₹',
      'school': 'Green Valley',
      'topup': {'online': true, 'gateway': 'Razorpay', 'reason': null, 'min': 50, 'max_balance': 10000, 'quick': [200, 500, 1000]},
      'can': {'change': true, 'freeze': false, 'unfreeze': true, 'topup': true},
      'alerts': {'purchase': false, 'topup': true, 'low_balance': true},
    });

    expect(s.walletId, 7);
    expect(s.balance, 220.5);
    expect(s.isFrozen, isTrue);
    expect(s.dailyLimit, 100);
    expect(s.perBillLimit, isNull);
    expect(s.schoolDaily, 500);
    expect(s.pinMode, 'above_amount');
    expect(s.pinAbove, 150);
    expect(s.name, 'Asha Rao');
    expect(s.canUnfreeze, isTrue);
    expect(s.canFreeze, isFalse);
    expect(s.canTopup, isTrue);
    expect(s.alertsOn, isTrue);
    expect(s.quickAmounts, [200, 500, 1000]);
    expect(s.money(s.balance), '₹220.50');
  });

  test('history line and checkout parse', () {
    final h = WalletHistoryItem.fromJson({
      'id': 1, 'type': 'purchase', 'label': 'Purchase', 'direction': 'debit', 'amount': 80, 'balance': 220,
      'at_label': '14 Oct, 01:10 PM', 'where': 'Main Canteen', 'bill': 'MAIN-2026-000001',
      'items': [{'name': 'Veg Sandwich', 'qty': 1, 'amount': 50}, {'name': 'Orange Juice', 'qty': 1, 'amount': 30}],
      'receipt': null, 'note': null,
    });
    expect(h.isCredit, isFalse);
    expect(h.items, ['Veg Sandwich ×1', 'Orange Juice ×1']);

    final c = TopupCheckout.fromJson({
      'topup_id': 9, 'topup_no': 'TOP-2026-000009', 'gateway': 'Razorpay', 'order_id': 'order_x', 'amount': 510,
      'amount_minor': 51000, 'currency': 'INR', 'key_id': 'rzp_test', 'payment_session_id': null, 'is_production': false,
    });
    expect(c.amountMinor, 51000);
    expect(c.keyId, 'rzp_test');
  });
}
