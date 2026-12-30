// lib/features/campus_wallet/domain/campus_wallet_models.dart

double _d(dynamic v) => v == null ? 0 : (v is num ? v.toDouble() : double.tryParse('$v') ?? 0);
double? _dn(dynamic v) => v == null ? null : _d(v);

/// My Campus Wallet in one payload (`GET /staff/campus-wallet`). The server
/// decides what may be changed (`can*`) and whether online top-up is offered —
/// the app only shows it.
class CampusWalletSummary {
  final int walletId;
  final double balance;
  final String status;
  final String statusLabel;
  final String? frozenReason;
  final double spentToday;
  final double? dailyLeft;
  final double? dailyLimit;
  final double? perBillLimit;
  final double? schoolDaily;
  final double? schoolPerBill;
  final double? lowBalanceAlert;
  final bool notifyPurchases;
  final String pinMode;
  final double? pinAbove;

  final String name;
  final String designation;
  final String? photoUrl;
  final String currency;
  final String schoolName;

  final bool onlineTopup;
  final String? gateway;
  final String? topupReason;
  final double minTopup;
  final double maxBalance;
  final List<double> quickAmounts;

  final bool canChange;
  final bool canFreeze;
  final bool canUnfreeze;
  final bool canTopup;
  final bool alertsOn;

  const CampusWalletSummary({
    required this.walletId,
    required this.balance,
    required this.status,
    required this.statusLabel,
    this.frozenReason,
    required this.spentToday,
    this.dailyLeft,
    this.dailyLimit,
    this.perBillLimit,
    this.schoolDaily,
    this.schoolPerBill,
    this.lowBalanceAlert,
    required this.notifyPurchases,
    required this.pinMode,
    this.pinAbove,
    required this.name,
    required this.designation,
    this.photoUrl,
    required this.currency,
    required this.schoolName,
    required this.onlineTopup,
    this.gateway,
    this.topupReason,
    required this.minTopup,
    required this.maxBalance,
    required this.quickAmounts,
    required this.canChange,
    required this.canFreeze,
    required this.canUnfreeze,
    required this.canTopup,
    required this.alertsOn,
  });

  bool get isFrozen => status == 'frozen';

  String money(double v) => '$currency${v.toStringAsFixed(2)}';

  factory CampusWalletSummary.fromJson(Map<String, dynamic> j) {
    final w = Map<String, dynamic>.from(j['wallet'] ?? {});
    final l = Map<String, dynamic>.from(w['limits'] ?? {});
    final h = Map<String, dynamic>.from(j['holder'] ?? {});
    final t = Map<String, dynamic>.from(j['topup'] ?? {});
    final can = Map<String, dynamic>.from(j['can'] ?? {});
    final alerts = Map<String, dynamic>.from(j['alerts'] ?? {});

    return CampusWalletSummary(
      walletId: (w['id'] as num?)?.toInt() ?? 0,
      balance: _d(w['balance']),
      status: '${w['status'] ?? 'active'}',
      statusLabel: '${w['status_label'] ?? ''}',
      frozenReason: w['frozen_reason'] as String?,
      spentToday: _d(w['spent_today']),
      dailyLeft: _dn(w['daily_left']),
      dailyLimit: _dn(l['daily']),
      perBillLimit: _dn(l['per_bill']),
      schoolDaily: _dn(l['school_daily']),
      schoolPerBill: _dn(l['school_per_bill']),
      lowBalanceAlert: _dn(w['low_balance_alert']),
      notifyPurchases: w['notify_purchases'] == true,
      pinMode: '${w['pin_mode'] ?? 'off'}',
      pinAbove: _dn(w['pin_above']),
      name: '${h['name'] ?? ''}',
      designation: '${h['designation'] ?? ''}',
      photoUrl: h['photo_url'] as String?,
      currency: '${j['currency'] ?? '₹'}',
      schoolName: '${j['school'] ?? 'School'}',
      onlineTopup: t['online'] == true,
      gateway: t['gateway'] as String?,
      topupReason: t['reason'] as String?,
      minTopup: _d(t['min']),
      maxBalance: _d(t['max_balance']),
      quickAmounts: (t['quick'] as List? ?? const [200, 500, 1000]).map(_d).toList(),
      canChange: can['change'] == true,
      canFreeze: can['freeze'] == true,
      canUnfreeze: can['unfreeze'] == true,
      canTopup: can['topup'] == true,
      alertsOn: alerts['purchase'] == true || alerts['low_balance'] == true,
    );
  }
}

/// One line of the wallet statement.
class WalletHistoryItem {
  final int id;
  final String label;
  final bool isCredit;
  final double amount;
  final double balance;
  final String when;
  final String? where;
  final String? receipt;
  final String? note;
  final List<String> items;

  const WalletHistoryItem({
    required this.id,
    required this.label,
    required this.isCredit,
    required this.amount,
    required this.balance,
    required this.when,
    this.where,
    this.receipt,
    this.note,
    this.items = const [],
  });

  factory WalletHistoryItem.fromJson(Map<String, dynamic> j) => WalletHistoryItem(
        id: (j['id'] as num).toInt(),
        label: '${j['label'] ?? ''}',
        isCredit: j['direction'] == 'credit',
        amount: _d(j['amount']),
        balance: _d(j['balance']),
        when: '${j['at_label'] ?? ''}',
        where: j['where'] as String?,
        receipt: j['receipt'] as String?,
        note: j['note'] as String?,
        items: (j['items'] as List? ?? []).map((e) => '${(e as Map)['name']} ×${e['qty']}').toList(),
      );
}

/// What the payment sheet needs to take a top-up.
class TopupCheckout {
  final int topupId;
  final String topupNo;
  final String gateway;
  final String orderId;
  final double amount;
  final int amountMinor;
  final String currency;
  final String? keyId;
  final String? paymentSessionId;
  final bool isProduction;

  const TopupCheckout({
    required this.topupId,
    required this.topupNo,
    required this.gateway,
    required this.orderId,
    required this.amount,
    required this.amountMinor,
    required this.currency,
    this.keyId,
    this.paymentSessionId,
    required this.isProduction,
  });

  factory TopupCheckout.fromJson(Map<String, dynamic> j) => TopupCheckout(
        topupId: (j['topup_id'] as num).toInt(),
        topupNo: '${j['topup_no']}',
        gateway: '${j['gateway']}',
        orderId: '${j['order_id']}',
        amount: _d(j['amount']),
        amountMinor: (j['amount_minor'] as num?)?.toInt() ?? 0,
        currency: '${j['currency'] ?? 'INR'}',
        keyId: j['key_id'] as String?,
        paymentSessionId: j['payment_session_id'] as String?,
        isProduction: j['is_production'] == true,
      );
}

/// Result of asking the server to check a top-up with the gateway.
class TopupStatus {
  final String status; // paid | pending | failed | cancelled
  final String message;

  const TopupStatus(this.status, this.message);

  bool get isPaid => status == 'paid';
}
