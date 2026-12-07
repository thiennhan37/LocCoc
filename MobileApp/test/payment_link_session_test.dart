import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/billing/data/payment_link_session.dart';

void main() {
  test('parses PayOS payment deep link including optional order code', () {
    final redirect = PaymentLinkSession.parseUri(
      Uri.parse('loccoc://payment/result?status=success&orderCode=123456'),
    );

    expect(redirect, isNotNull);
    expect(redirect!.status, 'success');
    expect(redirect.orderCode, 123456);
  });

  test('accepts Flutter route-form links and rejects other or invalid links', () {
    expect(
      PaymentLinkSession.parseRouteName('/payment/result?status=cancel')
          ?.status,
      'cancel',
    );
    expect(
      PaymentLinkSession.parseUri(Uri.parse('https://example.test/payment/result')),
      isNull,
    );
    expect(
      PaymentLinkSession.parseUri(
        Uri.parse('loccoc://payment/result?orderCode=not-a-number'),
      ),
      isNull,
    );
  });
}
