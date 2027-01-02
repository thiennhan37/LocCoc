import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/home/presentation/screens/home_screen.dart';
import 'package:mobile_app/main.dart';

void main() {
  testWidgets('shows the login form and social auth options', (tester) async {
    await tester.pumpWidget(const LocCocApp());
    await tester.pumpAndSettle();

    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Mật khẩu'), findsOneWidget);
    expect(find.text('Đăng ký'), findsOneWidget);
    expect(find.text('hoặc'), findsOneWidget);
    expect(find.text('Đăng nhập với Google'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
  });

  testWidgets('validates input fields correctly', (tester) async {
    await tester.pumpWidget(const LocCocApp());
    await tester.pumpAndSettle();

    // Tap login with empty fields
    await tester.tap(find.text('Đăng nhập'));
    await tester.pump();

    // Both email and password fields report required
    expect(find.text('Hãy nhập email của bạn'), findsOneWidget);
    expect(find.text('Hãy nhập mật khẩu'), findsOneWidget);

    // A phone number is not a LoginDto email.
    await tester.enterText(find.byType(TextFormField).first, '0901234567');
    await tester.enterText(find.byType(TextFormField).last, '123');
    await tester.tap(find.text('Đăng nhập'));
    await tester.pump();

    expect(find.text('Vui lòng nhập email hợp lệ.'), findsOneWidget);
  });

  testWidgets('logging in via explore button displays the LocCoc home screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const LocCocApp());
    await tester.pumpAndSettle();

    final demoButton = find.text('Khám phá bằng tài khoản thử');
    expect(demoButton, findsOneWidget);
    await tester.ensureVisible(demoButton);
    await tester.tap(demoButton);
    await tester.pumpAndSettle();

    // Verify: Navigated to HomeScreen and displays Home Page elements
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byTooltip('Chọn ảnh từ thư viện'), findsOneWidget);
    expect(find.text('Lịch sử'), findsOneWidget);
    expect(find.text('Một chút hôm nay.'), findsNothing);
    expect(find.text('Trang chủ'), findsOneWidget);
    expect(find.text('Kỷ niệm'), findsOneWidget);
    expect(find.text('Cá nhân'), findsOneWidget);
  });

  testWidgets('failed login keeps Demo as an independent entry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const LocCocApp());
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextFormField).first,
      'user@example.com',
    );
    await tester.enterText(find.byType(TextFormField).last, 'password123');
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();

    expect(find.text('Vào Demo'), findsNothing);
    expect(find.byType(HomeScreen), findsNothing);
    // The error snack bar sits over the pinned demo button until it times out.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    final demo = find.text('Khám phá bằng tài khoản thử');
    await tester.ensureVisible(demo);
    await tester.tap(demo);
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Lịch sử'), findsOneWidget);
  });
}
