import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/theme/app_theme.dart';
import 'package:mobile_app/core/theme/lc_tokens.dart';
import 'package:mobile_app/core/theme/theme_controller.dart';
import 'package:mobile_app/features/settings/presentation/settings_privacy_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'user_social_test.dart' as f;

void main() {
  testWidgets('appearance picker switches and persists the app theme', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final controller = ThemeController();
    addTearDown(controller.dispose);
    final api = f.apiFor((_) async => f.json({}));
    await tester.pumpWidget(
      ThemeScope(
        controller: controller,
        child: ValueListenableBuilder<ThemeMode>(
          valueListenable: controller,
          builder: (_, mode, _) => MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: mode,
            home: SettingsPrivacyScreen(
              account: api,
              onCurrentSessionRevoked: () async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in ['Sáng', 'Tối', 'Theo máy']) {
      expect(find.text(label), findsOneWidget);
    }
    Color background() =>
        tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor!;
    await tester.tap(find.byKey(const Key('theme_dark')));
    await tester.pumpAndSettle();
    expect(controller.value, ThemeMode.dark);
    expect(background(), LcTokens.dark.bg);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('appearance.theme_mode'), 'dark');

    await tester.tap(find.byKey(const Key('theme_light')));
    await tester.pumpAndSettle();
    expect(controller.value, ThemeMode.light);
    expect(background(), LcTokens.light.bg);

    final restored = ThemeController();
    addTearDown(restored.dispose);
    await restored.load();
    expect(restored.value, ThemeMode.light);
  });
}
