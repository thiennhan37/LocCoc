import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/features/auth/data/services/auth_api_client.dart';
import 'package:mobile_app/features/auth/domain/models/auth_session.dart';
import 'package:mobile_app/features/billing/data/billing_api_client.dart';
import 'package:mobile_app/features/billing/domain/models/billing_models.dart';

AuthSession _session() => const AuthSession(
  authenticated: true,
  user: AuthUser(
    id: '11111111-1111-4111-8111-111111111111',
    role: 'USER',
    status: 'ACTIVE',
  ),
  accessToken: 'test-access-token',
  refreshToken: 'test-refresh-token',
  tokenType: 'Bearer',
  expiresIn: 900,
  refreshExpiresIn: 2592000,
);

Map<String, dynamic> _envelope(Object? data) => {
  'success': true,
  'statusCode': 200,
  'message': 'Success',
  'timestamp': '2026-12-07T10:00:00Z',
  'data': data,
};

String? _header(http.Request request, String name) {
  for (final entry in request.headers.entries) {
    if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
  }
  return null;
}

void main() {
  test('checkout reuses a UUID v4 idempotency key and sends only Bearer identity', () async {
    final requests = <http.Request>[];
    final auth = AuthApiClient(
      baseUrl: 'https://gateway.example.test',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode(
            _envelope({
              'orderCode': 1001,
              'amount': 25000,
              'checkoutUrl': 'https://pay.payos.vn/web/checkout/abc',
              'qrCode': '000201010212',
            }),
          ),
          200,
        );
      }),
    );
    addTearDown(auth.close);
    final billing = BillingApiClient(authApi: auth, session: _session());
    final attempt = billing.startCheckout(4);
    expect(
      attempt.idempotencyKey,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );

    final first = await billing.createCheckout(attempt);
    final retry = await billing.createCheckout(attempt);

    expect(first.orderCode, 1001);
    expect(first.amount, 25000);
    expect(first.qrCode, '000201010212');
    expect(retry.orderCode, first.orderCode);
    expect(requests, hasLength(2));
    for (final request in requests) {
      expect(request.url.path, '/payments/create-checkout');
      expect(_header(request, 'authorization'), 'Bearer test-access-token');
      expect(_header(request, 'idempotency-key'), attempt.idempotencyKey);
      expect(_header(request, 'x-user-id'), isNull);
      expect(jsonDecode(request.body), {'tierId': 4});
    }
  });

  test('tier catalog unwraps the API envelope and JSON-string feature fields', () async {
    final auth = AuthApiClient(
      baseUrl: 'https://gateway.example.test',
      httpClient: MockClient((request) async {
        expect(request.url.path, '/subscriptions/tiers');
        expect(_header(request, 'authorization'), 'Bearer test-access-token');
        return http.Response(
          jsonEncode(
            _envelope([
              {
                'id': 4,
                'code': 'PRO',
                'name': 'Pro',
                'price': 25000.0,
                'durationDays': 30,
                'featuresJson': '["hd_quality","priority_support"]',
                'limitsJson': '{"max_devices":3}',
              },
            ]),
          ),
          200,
        );
      }),
    );
    addTearDown(auth.close);
    final billing = BillingApiClient(authApi: auth, session: _session());

    final tiers = await billing.getAvailableTiers();

    expect(tiers, hasLength(1));
    expect(tiers.single.features, ['hd_quality', 'priority_support']);
    expect(tiers.single.limits, {'max_devices': 3});
  });

  test('current subscription accepts a successful null data response', () async {
    final auth = AuthApiClient(
      baseUrl: 'https://gateway.example.test',
      httpClient: MockClient((_) async => http.Response(jsonEncode(_envelope(null)), 200)),
    );
    addTearDown(auth.close);
    final billing = BillingApiClient(authApi: auth, session: _session());

    expect(await billing.getCurrentSubscription(), isNull);
  });
}
