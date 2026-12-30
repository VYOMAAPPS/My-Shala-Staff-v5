import 'package:flutter_cashfree_pg_sdk/api/cferrorresponse/cferrorresponse.dart';
import 'package:flutter_cashfree_pg_sdk/api/cfpayment/cfwebcheckoutpayment.dart';
import 'package:flutter_cashfree_pg_sdk/api/cfpaymentgateway/cfpaymentgatewayservice.dart';
import 'package:flutter_cashfree_pg_sdk/api/cfsession/cfsession.dart';
import 'package:flutter_cashfree_pg_sdk/utils/cfenums.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../domain/campus_wallet_models.dart';

/// Opens the school gateway's payment sheet for a campus-wallet top-up (same as
/// the parent app). The sheet's own success/failure is only a hint: [onClosed]
/// always fires, and the screen then asks the SERVER to check the order with the
/// gateway (`/staff/campus-wallet/topup/status`). Nothing the SDK returns is
/// sent as proof, so nothing can be forged from the phone.
class CampusWalletPayment {
  final void Function(bool sheetSaidPaid, String? message) onClosed;
  final Razorpay _razorpay = Razorpay();
  bool _done = false;

  CampusWalletPayment({required this.onClosed}) {
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse _) => _finish(true, null));
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR,
        (PaymentFailureResponse r) => _finish(false, r.message ?? 'The payment was not completed.'));
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET,
        (ExternalWalletResponse r) => _finish(false, 'External wallets are not supported here.'));
  }

  void dispose() => _razorpay.clear();

  /// Returns false when this gateway cannot be opened in the app.
  bool start(TopupCheckout c, {required String schoolName}) {
    _done = false;
    switch (c.gateway) {
      case 'Razorpay':
        if ((c.keyId ?? '').isEmpty) return false;
        _razorpay.open({
          'key': c.keyId,
          'amount': c.amountMinor,
          'currency': c.currency,
          'order_id': c.orderId,
          'name': schoolName,
          'description': 'Campus wallet top-up ${c.topupNo}',
          'timeout': 300,
        });
        return true;
      case 'Cashfree':
        if ((c.paymentSessionId ?? '').isEmpty) return false;
        final service = CFPaymentGatewayService();
        service.setCallback(
          (String _) => _finish(true, null),
          (CFErrorResponse e, String _) => _finish(false, e.getMessage() ?? 'The payment was not completed.'),
        );
        final session = CFSessionBuilder()
            .setEnvironment(c.isProduction ? CFEnvironment.PRODUCTION : CFEnvironment.SANDBOX)
            .setOrderId(c.orderId)
            .setPaymentSessionId(c.paymentSessionId!)
            .build();
        service.doPayment(CFWebCheckoutPaymentBuilder().setSession(session).build());
        return true;
      default:
        return false;
    }
  }

  void _finish(bool ok, String? message) {
    if (_done) return;
    _done = true;
    onClosed(ok, message);
  }
}
