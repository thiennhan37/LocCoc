import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/billing/domain/models/billing_models.dart';

void main() {
  test('parses checkout expiry as UTC', () {
    final checkout = CheckoutResponseModel.fromJson({
      'orderCode': 123,
      'amount': 49000,
      'checkoutUrl': 'https://pay.payos.vn/web/example',
      'expiresAt': '2026-12-26T04:15:00Z',
    });

    expect(checkout.expiresAt, DateTime.utc(2026, 12, 26, 4, 15));
  });

  test('parses nested subscription, UTC expiry, and subscription status', () {
    final subscription = UserSubscriptionModel.fromJson({
      'id': 12,
      'userId': '11111111-1111-4111-8111-111111111111',
      'tier': {
        'id': 4,
        'code': 'PRO',
        'name': 'Pro',
        'price': 25000,
        'durationDays': 30,
        'featuresJson': '["hd"]',
        'limitsJson': '{"devices":3}',
      },
      'status': 'ACTIVE',
      'startDate': '2026-12-01T10:00:00',
      'endDate': '2026-12-31T10:00:00',
      'autoRenew': false,
    });

    expect(subscription.status, SubscriptionStatus.active);
    expect(subscription.expiresAt, DateTime.utc(2026, 12, 31, 10));
    expect(subscription.tier.features, ['hd']);
    expect(subscription.tier.limits, {'devices': 3});
  });

  test('parses a scheduled subscription as a known status', () {
    final subscription = UserSubscriptionModel.fromJson({
      'id': 13,
      'userId': '11111111-1111-4111-8111-111111111111',
      'tier': {
        'id': 4,
        'code': 'PRO',
        'name': 'Pro',
        'price': 25000,
        'durationDays': 30,
      },
      'status': 'SCHEDULED',
      'startDate': '2027-01-30T10:00:00',
      'endDate': '2027-03-01T10:00:00',
      'autoRenew': false,
    });

    expect(subscription.status, SubscriptionStatus.scheduled);
  });

  test('accepts only known payment and subscription statuses', () {
    final payment = PaymentTransactionModel.fromJson({
      'orderCode': 123,
      'userId': '11111111-1111-4111-8111-111111111111',
      'tierId': 4,
      'amount': 25000,
      'provider': 'PAYOS',
      'status': 'CANCELLED',
    });
    expect(payment.status, PaymentStatus.cancelled);

    expect(
      () => PaymentTransactionModel.fromJson({
        'orderCode': 123,
        'userId': '11111111-1111-4111-8111-111111111111',
        'tierId': 4,
        'amount': 25000,
        'provider': 'PAYOS',
        'status': 'UNKNOWN',
      }),
      throwsFormatException,
    );
  });

  test('rejects malformed JSON in tier features rather than masking it', () {
    expect(
      () => TierModel.fromJson({
        'id': 4,
        'code': 'PRO',
        'name': 'Pro',
        'price': 25000,
        'durationDays': 30,
        'featuresJson': '{broken',
        'limitsJson': '{}',
      }),
      throwsFormatException,
    );
  });
}
