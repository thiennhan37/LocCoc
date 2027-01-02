import 'package:flutter/material.dart';
import 'package:mobile_app/core/theme/phosphor_icons.dart';
import '../../../../core/theme/lc_tokens.dart';
import '../../../debug/developer_tools.dart';

enum HomeTab { home, memories, profile, friends, debug }

HomeTab homeTabFromLegacy(int index) => switch (index) {
  1 => HomeTab.memories,
  2 => HomeTab.profile,
  3 => HomeTab.friends,
  _ => HomeTab.home,
};

class HomeNavigation extends StatelessWidget {
  final HomeTab selected;
  final ValueChanged<HomeTab> onSelected;
  const HomeNavigation({
    super.key,
    required this.selected,
    required this.onSelected,
  });
  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final entries = <(HomeTab, IconData, IconData, String)>[
      (
        HomeTab.home,
        PhosphorIconsRegular.house,
        PhosphorIconsFill.house,
        'Trang chủ',
      ),
      (
        HomeTab.friends,
        PhosphorIconsRegular.users,
        PhosphorIconsFill.users,
        'Bạn bè',
      ),
      (
        HomeTab.memories,
        PhosphorIconsRegular.calendarBlank,
        PhosphorIconsFill.calendarBlank,
        'Kỷ niệm',
      ),
      (
        HomeTab.profile,
        PhosphorIconsRegular.user,
        PhosphorIconsFill.user,
        'Cá nhân',
      ),
      if (developerToolsEnabled)
        (
          HomeTab.debug,
          PhosphorIconsRegular.bug,
          PhosphorIconsFill.bug,
          'Debug',
        ),
    ];
    return Material(
      color: t.bg,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: t.line),
              boxShadow: [
                BoxShadow(
                  color: t.shadow,
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Row(
                children: [
                  for (final (tab, icon, activeIcon, label) in entries)
                    Expanded(
                      child: Semantics(
                        selected: selected == tab,
                        child: _NavItem(
                          key: ValueKey('home_tab_${tab.name}'),
                          icon: selected == tab ? activeIcon : icon,
                          label: label,
                          selected: selected == tab,
                          onTap: () => onSelected(tab),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final fg = selected ? t.accent : t.text2;
    return Material(
      color: selected ? t.accentSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: fg),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.2,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
