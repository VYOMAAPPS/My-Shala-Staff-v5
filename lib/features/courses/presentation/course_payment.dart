// lib/features/courses/presentation/course_payment.dart
import 'package:flutter_cashfree_pg_sdk/api/cferrorresponse/cferrorresponse.dart';
import 'package:flutter_cashfree_pg_sdk/api/cfpayment/cfwebcheckoutpayment.dart';
import 'package:flutter_cashfree_pg_sdk/api/cfpaymentgateway/cfpaymentgatewayservice.dart';
import 'package:flutter_cashfree_pg_sdk/api/cfsession/cfsession.dart';
import 'package:flutter_cashfree_pg_sdk/utils/cfenums.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../data/course_models.dart';

/// Opens the school gateway's payment sheet for a course order (the Canteen
/// top-up pattern). The sheet's own success / failure is only a hint:
/// [onClosed] always fires and the screen then asks the SERVER to check the
/// order with the gateway (`/courses/orders/{id}/status`). Nothing the SDK
/// returns is sent as proof, so nothing can be forged from the phone.
class CoursePayment {
  CoursePayment({required this.onClosed}) {
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse _) => _finish(true, null));
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse r) => _finish(false, r.message ?? 'The payment was not completed.'));
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse _) => _finish(false, 'External wallets are not supported here.'));
  }

  final void Function(bool sheetSaidPaid, String? message) onClosed;
  final Razorpay _razorpay = Razorpay();
  bool _done = false;

  void dispose() => _razorpay.clear();

  /// Returns false when this gateway cannot be opened in the app.
  bool start(CourseCheckout c, {required String schoolName, required String description}) {
    _done = false;
    switch (c.gateway) {
      case 'Razorpay':
        if ((c.keyId ?? '').isEmpty) return false;
        _razorpay.open({
          'key': c.keyId,
          'amount': c.amountMinor,
          'currency': c.currency,
          'order_id': c.gatewayOrderId,
          'name': schoolName,
          'description': description.length > 60 ? '${description.substring(0, 57)}...' : description,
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
            .setOrderId(c.gatewayOrderId)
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
