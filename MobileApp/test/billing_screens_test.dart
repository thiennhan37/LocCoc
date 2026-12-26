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
        if (request.url.path == '/subscriptions/history') {
          return http.Response(
            jsonEncode(
              _envelope([
                {
                  'id': 43,
                  'userId': _session.user.id,
                  'tier': _tier(id: 3, code: 'VIP', name: 'VIP', price: 60000),
                  'status': 'SCHEDULED',
                  'startDate': '2026-12-10T00:00:00',
                  'endDate': '2027-01-09T00:00:00',
                  'autoRenew': false,
                },
                {
                  'id': 44,
                  'userId': _session.user.id,
                  'tier': _tier(id: 2, code: 'PRO', name: 'Pro', price: 25000),
                  'status': 'SCHEDULED',
                  'startDate': '2027-01-09T00:00:00',
                  'endDate': '2027-02-08T00:00:00',
                  'autoRenew': false,
                },
              ]),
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
          headers: {'content-type': 'application/json; charset=utf-8'},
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
    expect(find.text('Gói tiếp theo: VIP'), findsOneWidget);
    expect(find.text('Sau đó: Pro'), findsOneWidget);
    expect(find.textContaining('Từ '), findsNWidgets(2));
    await tester.scrollUntilVisible(
      find.byKey(const Key('choose_tier_1')),
      100,
    );
    expect(find.byKey(const Key('choose_tier_1')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('choose_tier_1')))
          .onPressed,
      isNull,
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('choose_tier_2')),
      100,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('choose_tier_2')))
          .onPressed,
      isNull,
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('choose_tier_3')),
      100,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('choose_tier_3')))
          .onPressed,
      isNotNull,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'payment result trusts server status and refreshes subscription',
    (tester) async {
      final requestedPaths = <String>[];
      final requestedUris = <Uri>[];
      final account = _account(
        MockClient((request) async {
          requestedPaths.add(request.url.path);
          requestedUris.add(request.url);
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
      expect(
        requestedPaths,
        containsAll(['/payments/123', '/subscriptions/me']),
      );
      expect(
        requestedUris
            .singleWhere((uri) => uri.path == '/payments/123')
            .queryParameters,
        {'verifyProvider': 'true'},
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'checkout polls every four seconds and cancels polling on dispose',
    (tester) async {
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
                  'expiresAt': DateTime.now()
                      .toUtc()
                      .add(const Duration(minutes: 15))
                      .toIso8601String(),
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
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(statusChecks, 1);
      expect(find.textContaining('Thời gian thanh toán còn'), findsOneWidget);

      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      await tester.pump();
      expect(statusChecks, 2);

      await tester.pumpWidget(const SizedBox());
      final checksAtDispose = statusChecks;
      await tester.pump(const Duration(seconds: 8));
      await tester.pump();
      expect(statusChecks, checksAtDispose);
    },
  );

  testWidgets('checkout explains when the server omits its expiry time', (
    tester,
  ) async {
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();

    expect(
      find.text(
        'Máy chủ chưa gửi thời hạn thanh toán. Hãy khởi động lại Payment Service rồi tạo mã QR mới.',
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('checkout confirms and submits explicit payment cancellation', (
    tester,
  ) async {
    final requests = <http.Request>[];
    var wasCancelled = false;
    final account = _account(
      MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/payments/create-checkout') {
          return http.Response(
            jsonEncode(
              _envelope({
                'orderCode': 123,
                'amount': 60000,
                'checkoutUrl': 'https://pay.payos.vn/web/checkout/abc',
                'qrCode': '000201010212',
                'expiresAt': DateTime.now()
                    .toUtc()
                    .add(const Duration(minutes: 15))
                    .toIso8601String(),
              }),
            ),
            200,
          );
        }
        if (request.url.path == '/payments/123/cancel') {
          wasCancelled = true;
          return http.Response(
            jsonEncode(
              _envelope({
                'orderCode': 123,
                'userId': _session.user.id,
                'tierId': 3,
                'amount': 60000,
                'provider': 'PAYOS',
                'status': 'CANCELLED',
              }),
            ),
            200,
          );
        }
        if (request.url.path == '/payments/123') {
          return http.Response(
            jsonEncode(
              _envelope({
                'orderCode': 123,
                'userId': _session.user.id,
                'tierId': 3,
                'amount': 60000,
                'provider': 'PAYOS',
                'status': wasCancelled ? 'CANCELLED' : 'PENDING',
              }),
            ),
            200,
          );
        }
        return http.Response(jsonEncode(_envelope(null)), 200);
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pump();
    final cancelButton = find.widgetWithText(TextButton, 'Hủy giao dịch');
    await tester.tap(cancelButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Hủy giao dịch?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Hủy giao dịch'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();

    expect(
      requests.any(
        (request) =>
            request.method == 'POST' &&
            request.url.path == '/payments/123/cancel',
      ),
      isTrue,
    );
    expect(find.text('Giao dịch đã hủy'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('checkout explains when the Gateway cannot be reached', (
    tester,
  ) async {
    final account = _account(
      MockClient((_) async => throw http.ClientException('Connection refused')),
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

    expect(
      find.text(
        'Không kết nối được Gateway (cổng 8080). Hãy khởi động Gateway và Payment Service rồi thử lại.',
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('checkout reports PayOS provider failures distinctly', (
    tester,
  ) async {
    final account = _account(
      MockClient(
        (_) async => http.Response(
          jsonEncode({
            'success': false,
            'statusCode': 502,
            'message': 'Payment provider is temporarily unavailable',
            'data': null,
          }),
          502,
        ),
      ),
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

    expect(
      find.text(
        'PayOS hoặc Payment Service chưa thể tạo liên kết. Hãy kiểm tra cấu hình PayOS và log Payment Service.',
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });
}
