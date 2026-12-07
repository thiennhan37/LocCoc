import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/core/theme/app_theme.dart';
import 'package:mobile_app/features/auth/data/services/auth_api_client.dart';
import 'package:mobile_app/features/auth/domain/models/auth_session.dart';
import 'package:mobile_app/features/billing/data/billing_api_client.dart';
import 'package:mobile_app/features/billing/domain/models/billing_models.dart';
import 'package:mobile_app/features/billing/presentation/payos_checkout_screen.dart';
import 'package:mobile_app/features/billing/presentation/payment_result_screen.dart';
import 'package:mobile_app/features/billing/presentation/subscription_plans_screen.dart';
import 'package:mobile_app/features/users/data/user_api_client.dart';

const _session = AuthSession(
  authenticated: true,
  user: AuthUser(
    id: '11111111-1111-4111-8111-111111111111',
    role: 'USER',
    status: 'ACTIVE',
  ),
  accessToken: 'test-token',
  refreshToken: 'test-refresh',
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

Map<String, dynamic> _tier({
  required int id,
  required String code,
  required String name,
  required num price,
}) => {
  'id': id,
  'code': code,
  'name': name,
  'price': price,
  'durationDays': 30,
  'featuresJson': '["hd_quality"]',
  'limitsJson': '{"max_devices":2}',
};

UserApiClient _account(http.Client client) {
  final auth = AuthApiClient(
    baseUrl: 'https://gateway.example.test',
    httpClient: client,
  );
  return UserApiClient(auth: auth, session: _session);
}

void main() {
  testWidgets('plans display current tier and disable free/current checkout', (
    tester,
  ) async {
    final account = _account(
      MockClient((request) async {
        if (request.url.path == '/subscriptions/me') {
          return http.Response(
            jsonEncode(
              _envelope({
                'id': 42,
                'userId': _session.user.id,
                'tier': _tier(id: 2, code: 'PRO', name: 'Pro', price: 25000),
                'status': 'ACTIVE',
                'startDate': '2026-11-10T00:00:00',
                'endDate': '2026-12-10T00:00:00',
                'autoRenew': false,
              }),
            ),
            200,
          );
        }
        return http.Response(
          jsonEncode(
            _envelope([
              _tier(id: 1, code: 'FREE', name: 'Miễn phí', price: 0),
              _tier(id: 2, code: 'PRO', name: 'Pro', price: 25000),
              _tier(id: 3, code: 'VIP', name: 'VIP', price: 60000),
            ]),
          ),
          200,
        );
      }),
    );
    addTearDown(account.auth.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: SubscriptionPlansScreen(
          account: account,
          billing: BillingApiClient.forUserApi(account),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Gói hiện tại'), findsWidgets);
    expect(find.text('Pro'), findsWidgets);
    expect(find.byKey(const Key('choose_tier_1')), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byKey(const Key('choose_tier_1'))).onPressed,
      isNull,
    );
    expect(
      tester.widget<FilledButton>(find.byKey(const Key('choose_tier_2'))).onPressed,
      isNull,
    );
    expect(
      tester.widget<FilledButton>(find.byKey(const Key('choose_tier_3'))).onPressed,
      isNotNull,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('payment result trusts server status and refreshes subscription', (
    tester,
  ) async {
    final requestedPaths = <String>[];
    final account = _account(
      MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path == '/payments/123') {
          return http.Response(
            jsonEncode(
              _envelope({
                'orderCode': 123,
                'userId': _session.user.id,
                'tierId': 3,
                'amount': 60000,
                'provider': 'PAYOS',
                'paymentReference': 'bank-ref',
                'status': 'FAILED',
              }),
            ),
            200,
          );
        }
        return http.Response(jsonEncode(_envelope(null)), 200);
      }),
    );
    addTearDown(account.auth.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: PaymentResultScreen(
          account: account,
          billing: BillingApiClient.forUserApi(account),
          orderCode: 123,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Thanh toán thất bại'), findsOneWidget);
    expect(requestedPaths, containsAll(['/payments/123', '/subscriptions/me']));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('checkout polls every four seconds and cancels polling on dispose', (
    tester,
  ) async {
    var statusChecks = 0;
    final account = _account(
      MockClient((request) async {
        if (request.url.path == '/payments/create-checkout') {
          return http.Response(
            jsonEncode(
              _envelope({
                'orderCode': 123,
                'amount': 60000,
                'checkoutUrl': 'https://pay.payos.vn/web/checkout/abc',
                'qrCode': '000201010212',
              }),
            ),
            200,
          );
        }
        statusChecks++;
        return http.Response(
          jsonEncode(
            _envelope({
              'orderCode': 123,
              'userId': _session.user.id,
              'tierId': 3,
              'amount': 60000,
              'provider': 'PAYOS',
              'status': 'PENDING',
            }),
          ),
          200,
        );
      }),
    );
    addTearDown(account.auth.close);
    final billing = BillingApiClient.forUserApi(account);
    final tier = TierModel.fromJson(
      _tier(id: 3, code: 'VIP', name: 'VIP', price: 60000),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: PayOSCheckoutScreen(
          account: account,
          billing: billing,
          tier: tier,
          attempt: billing.startCheckout(tier.id),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(statusChecks, 1);

    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    await tester.pump();
    expect(statusChecks, 2);

    await tester.pumpWidget(const SizedBox());
    final checksAtDispose = statusChecks;
    await tester.pump(const Duration(seconds: 8));
    await tester.pump();
    expect(statusChecks, checksAtDispose);
  });
}
