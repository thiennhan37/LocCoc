import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/subscriptions/presentation/subscription_screen.dart';

import 'user_social_test.dart' as fixtures;

void main() {
  testWidgets(
    'shows Gold and VIP and creates checkout only after confirmation',
    (tester) async {
      var checkouts = 0;
      final planRows = [
        {
          'id': 2,
          'code': 'GOLD',
          'name': 'Gói GOLD',
          'price': 1000,
          'durationDays': 30,
        },
        {
          'id': 3,
          'code': 'VIP',
          'name': 'Gói VIP',
          'price': 2000,
          'durationDays': 30,
        },
      ];
      final account = fixtures.apiFor((request) async {
        expect(request.headers['Authorization'], 'Bearer old-access');
        return switch (request.url.path) {
          '/subscriptions/plans' => fixtures.json({'data': planRows}),
          '/subscriptions/me' ||
          '/payments/current' => fixtures.json({'data': null}),
          '/payments/create-checkout' => () {
            checkouts++;
            expect(request.method, 'POST');
            expect(jsonDecode(request.body), {'tierId': 3});
            return fixtures.json({'message': 'PayOS chưa được cấu hình.'}, 503);
          }(),
          _ => throw StateError('Unexpected endpoint'),
        };
      });
      await tester.pumpWidget(
        MaterialApp(
          home: SubscriptionScreen(
            account: account,
            onSessionExpired: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Gói Gold'), findsOneWidget);
      expect(find.text('Gói VIP'), findsOneWidget);
      expect(find.textContaining('2.000đ'), findsWidgets);
      expect(find.textContaining('/ 30 ngày'), findsWidgets);
      await tester.tap(find.text('Chọn VIP'));
      await tester.pumpAndSettle();
      expect(checkouts, 0);
      await tester.tap(find.text('Tiếp tục với PayOS'));
      await tester.pumpAndSettle();
      expect(checkouts, 1);
      expect(
        find.text('PayOS chưa được cấu hình trên máy chủ.'),
        findsOneWidget,
      );
    },
  );
}
