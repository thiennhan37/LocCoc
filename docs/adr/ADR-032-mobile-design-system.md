# ADR-032: Mobile design system and light/dark themes

Date: 2027-01-02 · Status: Accepted

## Context

The Flutter app mixed four colour schemes: the light `AppColors` routes, the
always-dark `HomeColors` shell, an ad-hoc amber camera accent and unstyled
Material 3 defaults. Switching from a Home tab to a pushed screen flipped
between black and cream. The redesign in `loccoc-redesign.pen` defines one
token set with light and dark values, the Be Vietnam Pro typeface, Phosphor
icons and shared components, plus an appearance setting (Sáng / Tối / Theo máy).

## Decision

- `lib/core/theme/lc_tokens.dart` holds the design variables one to one as a
  `ThemeExtension` (`LcTokens.light`, `LcTokens.dark`) and the type scale
  (`LcType`). Screens read colours with `context.lc`, never literals.
- `AppTheme.build(tokens, brightness)` derives the full `ThemeData` (buttons,
  inputs, chips, sheets, dialogs, snack bars) for both modes.
- `ThemeController` stores the appearance choice in `SharedPreferences`;
  `MaterialApp` receives `theme`, `darkTheme` and `themeMode`.
- Shared widgets live in `lib/core/widgets/lc_widgets.dart` (`LcButton` in the
  eight design variants, `LcCircleButton`, `LcTopBar`, `LcChip`, list rows,
  notices, empty states, viewfinder corners).
- Fonts are bundled (`assets/fonts`), not fetched at runtime. Phosphor fonts
  are bundled too: `phosphor_flutter` 2.1.0 no longer compiles on Flutter 3.47
  because `IconData` became `final`, so `phosphor_icons.dart` is generated from
  its codepoints.
- `HomeColors` is removed; Home follows the app theme.

## Consequences

Every colour change is a token change. Screens are migrated area by area; a
screen still using literals keeps working but will not follow dark mode until
migrated. Photo surfaces (camera preview, editor, full-screen viewer) may keep
dark overlays on purpose because they sit on images.
