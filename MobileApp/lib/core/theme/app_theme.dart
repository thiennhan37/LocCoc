import 'package:flutter/material.dart';
import 'phosphor_icons.dart';
import 'lc_tokens.dart';

/// Light and dark themes built from [LcTokens] (loccoc-redesign.pen).
class AppTheme {
  static ThemeData get lightTheme => build(LcTokens.light, Brightness.light);
  static ThemeData get darkTheme => build(LcTokens.dark, Brightness.dark);

  static ThemeData build(LcTokens t, Brightness brightness) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: t.accent,
      onPrimary: t.onAccent,
      primaryContainer: t.accentSoft,
      onPrimaryContainer: t.accent,
      secondary: t.ink,
      onSecondary: t.onInk,
      secondaryContainer: t.surface2,
      onSecondaryContainer: t.text,
      tertiary: t.success,
      onTertiary: t.surface,
      surface: t.surface,
      onSurface: t.text,
      onSurfaceVariant: t.text2,
      surfaceContainerLowest: t.bg,
      surfaceContainerLow: t.surface,
      surfaceContainer: t.surface,
      surfaceContainerHigh: t.surface2,
      surfaceContainerHighest: t.surface2,
      error: t.danger,
      onError: t.onDanger,
      errorContainer: t.dangerSoft,
      onErrorContainer: t.danger,
      outline: t.text3,
      outlineVariant: t.line,
      shadow: t.shadow,
      scrim: t.scrim,
      inverseSurface: t.ink,
      onInverseSurface: t.onInk,
      inversePrimary: t.accentSoft,
    );
    final control = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(LcTokens.rControl),
    );
    final card = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(LcTokens.rCard),
    );
    final base = ThemeData(brightness: brightness, useMaterial3: true);
    final text = base.textTheme
        .copyWith(
          headlineMedium: LcType.tabTitle,
          headlineSmall: LcType.contentTitle,
          titleLarge: LcType.contentTitle,
          titleMedium: LcType.barTitle,
          titleSmall: LcType.label,
          bodyLarge: LcType.body,
          bodyMedium: LcType.body,
          bodySmall: LcType.caption,
          labelLarge: LcType.bodyStrong,
          labelMedium: LcType.label,
          labelSmall: LcType.badge,
        )
        .apply(
          fontFamily: LcTokens.fontFamily,
          bodyColor: t.text,
          displayColor: t.text,
        );
    OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(LcTokens.rControl),
      borderSide: BorderSide(color: c, width: w),
    );
    const buttonText = TextStyle(
      fontFamily: LcTokens.fontFamily,
      fontSize: 15,
      fontWeight: FontWeight.w600,
    );
    TextStyle f(TextStyle s, Color c) =>
        s.copyWith(color: c, fontFamily: LcTokens.fontFamily);
    return base.copyWith(
      colorScheme: scheme,
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) =>
            const Icon(PhosphorIconsBold.caretLeft, size: 20),
        closeButtonIconBuilder: (_) =>
            const Icon(PhosphorIconsBold.x, size: 20),
      ),
      extensions: [t],
      scaffoldBackgroundColor: t.bg,
      canvasColor: t.bg,
      dividerColor: t.line,
      textTheme: text,
      primaryTextTheme: text,
      iconTheme: IconThemeData(color: t.text, size: 22),
      appBarTheme: AppBarTheme(
        backgroundColor: t.bg,
        foregroundColor: t.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: f(LcType.barTitle, t.text),
      ),
      cardTheme: CardThemeData(
        color: t.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: card.copyWith(side: BorderSide(color: t.line)),
      ),
      dividerTheme: DividerThemeData(color: t.line, thickness: 1, space: 1),
      listTileTheme: ListTileThemeData(
        iconColor: t.text2,
        textColor: t.text,
        shape: control,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.surface,
        surfaceTintColor: Colors.transparent,
        shape: card,
        titleTextStyle: f(LcType.contentTitle, t.text),
        contentTextStyle: f(LcType.body, t.text2),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.surface,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: t.scrim,
        dragHandleColor: t.line,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(LcTokens.rCard),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: t.surface,
        surfaceTintColor: Colors.transparent,
        shape: control.copyWith(side: BorderSide(color: t.line)),
        textStyle: f(LcType.body, t.text),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: t.surface,
        selectedColor: t.ink,
        disabledColor: t.surface2,
        checkmarkColor: t.onInk,
        labelStyle: f(
          LcType.label,
          t.text,
        ).copyWith(fontWeight: FontWeight.w500),
        secondaryLabelStyle: f(LcType.label, t.onInk),
        side: BorderSide(color: t.line),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStatePropertyAll(t.surface),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? t.accent : t.text3,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? t.accent : null,
        ),
        checkColor: WidgetStatePropertyAll(t.onAccent),
        side: BorderSide(color: t.text3, width: 1.5),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? t.accent : t.text3,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: t.accent,
        linearTrackColor: t.surface2,
        circularTrackColor: Colors.transparent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: t.accent,
          foregroundColor: t.onAccent,
          disabledBackgroundColor: t.surface2,
          disabledForegroundColor: t.text3,
          minimumSize: const Size(52, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          textStyle: buttonText,
          shape: control,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: t.accent,
          foregroundColor: t.onAccent,
          disabledBackgroundColor: t.surface2,
          disabledForegroundColor: t.text3,
          elevation: 0,
          minimumSize: const Size(52, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          textStyle: buttonText,
          shape: control,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: t.surface2,
          foregroundColor: t.text,
          disabledForegroundColor: t.text3,
          minimumSize: const Size(52, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          side: BorderSide.none,
          textStyle: buttonText,
          shape: control,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: t.accent,
          disabledForegroundColor: t.text3,
          minimumSize: const Size(48, 48),
          textStyle: buttonText,
          shape: control,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: t.text),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: t.accent,
        foregroundColor: t.onAccent,
        elevation: 0,
        shape: control,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: t.surface,
          foregroundColor: t.text2,
          selectedBackgroundColor: t.accentSoft,
          selectedForegroundColor: t.accent,
          side: BorderSide(color: t.line),
          textStyle: buttonText,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: t.text,
        unselectedLabelColor: t.text2,
        indicatorColor: t.accent,
        dividerColor: t.line,
        labelStyle: f(LcType.label, t.text),
        unselectedLabelStyle: f(
          LcType.label,
          t.text2,
        ).copyWith(fontWeight: FontWeight.w500),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: t.ink,
        contentTextStyle: f(LcType.body, t.onInk),
        actionTextColor: t.accentSoft,
        shape: control,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: t.surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: t.surface,
        headerForegroundColor: t.text,
        shape: card,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: t.accent,
        selectionColor: t.accentSoft,
        selectionHandleColor: t.accent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        prefixIconColor: t.text2,
        suffixIconColor: t.text2,
        border: field(t.line),
        enabledBorder: field(t.line),
        disabledBorder: field(t.line),
        focusedBorder: field(t.accent, 1.5),
        errorBorder: field(t.danger),
        focusedErrorBorder: field(t.danger, 1.5),
        labelStyle: f(LcType.body, t.text2),
        floatingLabelStyle: f(LcType.label, t.text),
        hintStyle: f(LcType.body, t.text3),
        helperStyle: f(LcType.caption, t.text2),
        errorStyle: f(
          LcType.caption,
          t.danger,
        ).copyWith(fontWeight: FontWeight.w500),
        helperMaxLines: 4,
        errorMaxLines: 4,
      ),
    );
  }
}
