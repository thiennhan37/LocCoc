import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/billing/domain/models/billing_models.dart';

void main() {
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
