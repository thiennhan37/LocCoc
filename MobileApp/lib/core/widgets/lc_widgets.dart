import 'package:flutter/material.dart';
import '../theme/lc_tokens.dart';

/// Shared components from the "Thành phần dùng chung" board.

enum LcButtonKind { primary, tonal, neutral, ghost, danger, dangerSoft, ink }

/// 52px control-radius button in the design's eight variants.
class LcButton extends StatelessWidget {
  const LcButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = LcButtonKind.primary,
    this.icon,
    this.loading = false,
    this.expand = true,
    this.height = 52,
  });

  final String label;
  final VoidCallback? onPressed;
  final LcButtonKind kind;
  final IconData? icon;
  final bool loading;
  final bool expand;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final (bg, fg) = switch (kind) {
      LcButtonKind.primary => (t.accent, t.onAccent),
      LcButtonKind.tonal => (t.accentSoft, t.accent),
      LcButtonKind.neutral => (t.surface2, t.text),
      LcButtonKind.ghost => (Colors.transparent, t.accent),
      LcButtonKind.danger => (t.danger, t.onDanger),
      LcButtonKind.dangerSoft => (t.dangerSoft, t.danger),
      LcButtonKind.ink => (t.ink, t.onInk),
    };
    final enabled = onPressed != null && !loading;
    final child = loading
        ? SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
              Flexible(
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          );
    final button = TextButton(
      onPressed: enabled ? onPressed : null,
      style: TextButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        disabledBackgroundColor: kind == LcButtonKind.ghost
            ? Colors.transparent
            : t.surface2,
        disabledForegroundColor: t.text3,
        minimumSize: Size(0, height),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        textStyle: LcType.bodyStrong.copyWith(fontFamily: LcTokens.fontFamily),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LcTokens.rControl),
        ),
      ),
      child: child,
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// 44px round icon button used in headers ("Trái" / "Phải" slots).
class LcCircleButton extends StatelessWidget {
  const LcCircleButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.badge = 0,
    this.size = 44,
    this.filled = true,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final int badge;
  final double size;
  final bool filled;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    Widget glyph = Icon(icon, size: 22, color: foreground ?? t.text);
    if (badge > 0) {
      glyph = Badge(
        backgroundColor: t.accent,
        textColor: t.onAccent,
        offset: const Offset(10, -10),
        label: Text(badge > 99 ? '99+' : '$badge'),
        child: glyph,
      );
    }
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      constraints: BoxConstraints.tightFor(width: size, height: size),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        backgroundColor: filled ? (background ?? t.surface2) : null,
        disabledBackgroundColor: filled ? (background ?? t.surface2) : null,
        shape: const CircleBorder(),
      ),
      icon: glyph,
    );
  }
}

/// "Thanh tiêu đề": round back button, centred title, optional trailing slot.
class LcTopBar extends StatelessWidget implements PreferredSizeWidget {
  const LcTopBar({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
    this.showBack = true,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool showBack;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final canPop = Navigator.of(context).canPop();
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                child: showBack && (onBack != null || canPop)
                    ? LcCircleButton(
                        icon: Icons.arrow_back_ios_new_rounded,
                        tooltip: 'Quay lại',
                        onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: LcType.barTitle.copyWith(color: t.text),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(width: 44, child: trailing),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chip with the design's unselected (surface) and selected (ink) looks.
class LcChip extends StatelessWidget {
  const LcChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final fg = selected ? t.onInk : t.text;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? t.ink : t.surface,
        shape: StadiumBorder(side: BorderSide(color: selected ? t.ink : t.line)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 6)],
                Text(
                  label,
                  style: LcType.label.copyWith(
                    color: fg,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small status pill ("Còn hiệu lực", "Chờ thanh toán").
class LcStatusPill extends StatelessWidget {
  const LcStatusPill({super.key, required this.label, required this.tone, this.icon});

  final String label;
  final LcTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = tone.colors(context.lc);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 4)],
          Text(label, style: LcType.badge.copyWith(color: fg)),
        ],
      ),
    );
  }
}

enum LcTone {
  accent,
  success,
  warning,
  danger,
  neutral;

  (Color, Color) colors(LcTokens t) => switch (this) {
    LcTone.accent => (t.accentSoft, t.accent),
    LcTone.success => (t.successSoft, t.success),
    LcTone.warning => (t.warningSoft, t.warning),
    LcTone.danger => (t.dangerSoft, t.danger),
    LcTone.neutral => (t.surface2, t.text2),
  };
}

/// Inline notice box (warning / error / info) used across forms and sheets.
class LcNotice extends StatelessWidget {
  const LcNotice({
    super.key,
    required this.message,
    this.title,
    this.tone = LcTone.warning,
    this.icon,
    this.actions = const [],
  });

  final String? title;
  final String message;
  final LcTone tone;
  final IconData? icon;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final (bg, fg) = tone.colors(t);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(LcTokens.rControl),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? Icons.warning_rounded, size: 20, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(title!, style: LcType.label.copyWith(color: t.text)),
                Text(message, style: LcType.caption.copyWith(color: t.text2)),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(spacing: 16, children: actions),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Grouped list card with dividers ("Cài đặt", "Hồ sơ" rows).
class LcListCard extends StatelessWidget {
  const LcListCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(LcTokens.rCard),
        border: Border.all(color: t.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 68, color: t.line),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Row with a tinted icon tile, title, subtitle and chevron.
class LcListRow extends StatelessWidget {
  const LcListRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.danger = false,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool danger;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final fg = danger ? t.danger : t.accent;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: danger ? t.dangerSoft : t.accentSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: fg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: LcType.bodyStrong.copyWith(color: danger ? t.danger : t.text),
                  ),
                  if (subtitle != null)
                    Text(subtitle!, style: LcType.caption.copyWith(color: t.text2)),
                ],
              ),
            ),
            trailing ?? Icon(Icons.chevron_right_rounded, color: t.text3),
          ],
        ),
      ),
    );
  }
}

/// Section label above grouped content.
class LcSectionLabel extends StatelessWidget {
  const LcSectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: LcType.label.copyWith(color: context.lc.text2)),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Empty / error state block: icon tile, title, message, actions.
class LcEmptyState extends StatelessWidget {
  const LcEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actions = const [],
    this.framed = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final List<Widget> actions;
  final bool framed;

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final tile = Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        color: framed ? t.surface : t.accentSoft,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Icon(icon, size: 38, color: t.accent),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (framed) LcViewfinder(size: 140, child: tile) else tile,
          const SizedBox(height: 20),
          Text(
            title,
            textAlign: TextAlign.center,
            style: LcType.barTitle.copyWith(color: t.text, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: LcType.body.copyWith(color: t.text2, fontSize: 14),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

/// Accent corner brackets around a child ("Khung ngắm").
class LcViewfinder extends StatelessWidget {
  const LcViewfinder({super.key, required this.size, required this.child, this.color});
  final double size;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _CornerPainter(color ?? context.lc.accent),
      child: Center(child: child),
    ),
  );
}

class _CornerPainter extends CustomPainter {
  _CornerPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final arm = size.width * 0.24;
    const r = 16.0;
    final w = size.width, h = size.height;
    for (final (sx, sy) in [(0.0, 0.0), (w, 0.0), (0.0, h), (w, h)]) {
      final dx = sx == 0 ? 1.0 : -1.0, dy = sy == 0 ? 1.0 : -1.0;
      final path = Path()
        ..moveTo(sx, sy + dy * arm)
        ..lineTo(sx, sy + dy * r)
        ..quadraticBezierTo(sx, sy, sx + dx * r, sy)
        ..lineTo(sx + dx * arm, sy);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.color != color;
}
