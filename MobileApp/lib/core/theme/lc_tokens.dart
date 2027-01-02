import 'package:flutter/material.dart';

/// Design tokens from `loccoc-redesign.pen` (page "3 · Hệ thiết kế").
///
/// Every screen reads colours through `context.lc` so light and dark mode
/// come from one source. Names mirror the design variables one to one.
@immutable
class LcTokens extends ThemeExtension<LcTokens> {
  const LcTokens({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.line,
    required this.text,
    required this.text2,
    required this.text3,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.danger,
    required this.onDanger,
    required this.dangerSoft,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.ink,
    required this.onInk,
    required this.feature,
    required this.onFeature,
    required this.scrim,
    required this.photo,
    required this.shadow,
  });

  final Color bg;
  final Color surface;
  final Color surface2;
  final Color line;
  final Color text;
  final Color text2;
  final Color text3;
  final Color accent;
  final Color onAccent;
  final Color accentSoft;
  final Color danger;
  final Color onDanger;
  final Color dangerSoft;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color ink;
  final Color onInk;
  final Color feature;
  final Color onFeature;
  final Color scrim;
  final Color photo;
  final Color shadow;

  static const rControl = 16.0;
  static const rCard = 24.0;
  static const rPhoto = 44.0;
  static const fontFamily = 'Be Vietnam Pro';

  static const light = LcTokens(
    bg: Color(0xFFFBF8F7),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF3ECEA),
    line: Color(0xFFE9DFDC),
    text: Color(0xFF261B19),
    text2: Color(0xFF6F5F5B),
    text3: Color(0xFF8A7974),
    accent: Color(0xFFC23E2C),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFFDE7E2),
    danger: Color(0xFFA3123D),
    onDanger: Color(0xFFFFFFFF),
    dangerSoft: Color(0xFFFBE4EA),
    success: Color(0xFF1E7048),
    successSoft: Color(0xFFDFF3E7),
    warning: Color(0xFF845400),
    warningSoft: Color(0xFFFFEFCB),
    ink: Color(0xFF2B1F1D),
    onInk: Color(0xFFFFFFFF),
    feature: Color(0xFF2B1F1D),
    onFeature: Color(0xFFFFFFFF),
    scrim: Color(0x8C1F120F),
    photo: Color(0xFF2B2220),
    shadow: Color(0x295A2A20),
  );

  static const dark = LcTokens(
    bg: Color(0xFF141010),
    surface: Color(0xFF201A19),
    surface2: Color(0xFF2E2624),
    line: Color(0xFF3A302E),
    text: Color(0xFFF9F1EF),
    text2: Color(0xFFBBABA6),
    text3: Color(0xFF94847F),
    accent: Color(0xFFFF8C78),
    onAccent: Color(0xFF2E0B05),
    accentSoft: Color(0xFF43211B),
    danger: Color(0xFFFF8AA6),
    onDanger: Color(0xFF3A0616),
    dangerSoft: Color(0xFF431823),
    success: Color(0xFF7AD6A6),
    successSoft: Color(0xFF183526),
    warning: Color(0xFFF3C262),
    warningSoft: Color(0xFF3B2C10),
    ink: Color(0xFFF6E9E5),
    onInk: Color(0xFF261B19),
    feature: Color(0xFF4B2018),
    onFeature: Color(0xFFFFF4F1),
    scrim: Color(0xA6000000),
    photo: Color(0xFF2B2220),
    shadow: Color(0x80000000),
  );

  @override
  LcTokens copyWith() => this;

  @override
  LcTokens lerp(ThemeExtension<LcTokens>? other, double t) {
    if (other is! LcTokens) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return LcTokens(
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      surface2: l(surface2, other.surface2),
      line: l(line, other.line),
      text: l(text, other.text),
      text2: l(text2, other.text2),
      text3: l(text3, other.text3),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      accentSoft: l(accentSoft, other.accentSoft),
      danger: l(danger, other.danger),
      onDanger: l(onDanger, other.onDanger),
      dangerSoft: l(dangerSoft, other.dangerSoft),
      success: l(success, other.success),
      successSoft: l(successSoft, other.successSoft),
      warning: l(warning, other.warning),
      warningSoft: l(warningSoft, other.warningSoft),
      ink: l(ink, other.ink),
      onInk: l(onInk, other.onInk),
      feature: l(feature, other.feature),
      onFeature: l(onFeature, other.onFeature),
      scrim: l(scrim, other.scrim),
      photo: l(photo, other.photo),
      shadow: l(shadow, other.shadow),
    );
  }
}

/// Type scale from the design system.
abstract final class LcType {
  static const tabTitle = TextStyle(
    fontFamily: LcTokens.fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );
  static const contentTitle = TextStyle(
    fontFamily: LcTokens.fontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );
  static const barTitle = TextStyle(
    fontFamily: LcTokens.fontFamily,
    fontSize: 17,
    fontWeight: FontWeight.w600,
    height: 1.45,
  );
  static const body = TextStyle(
    fontFamily: LcTokens.fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );
  static const bodyStrong = TextStyle(
    fontFamily: LcTokens.fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.45,
  );
  static const label = TextStyle(
    fontFamily: LcTokens.fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.45,
  );
  static const caption = TextStyle(
    fontFamily: LcTokens.fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );
  static const badge = TextStyle(
    fontFamily: LcTokens.fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );
}

extension LcContext on BuildContext {
  /// Current design tokens; falls back to light outside a themed tree.
  LcTokens get lc => Theme.of(this).extension<LcTokens>() ?? LcTokens.light;
}
