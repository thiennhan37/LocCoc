import 'package:mobile_app/core/theme/lc_tokens.dart';
import 'change_password_screen.dart';
import '../../users/presentation/discovery_privacy_screen.dart';
import '../../users/presentation/friends_screen.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../users/data/user_api_client.dart';
import '../data/login_history_api.dart';
import 'login_history_screen.dart';

class SettingsPrivacyScreen extends StatefulWidget {
  final UserApiClient account;
  final Future<void> Function() onCurrentSessionRevoked;
  const SettingsPrivacyScreen({
    super.key,
    required this.account,
    required this.onCurrentSessionRevoked,
  });
  @override
  State<SettingsPrivacyScreen> createState() => _SettingsPrivacyScreenState();
}

class _SettingsPrivacyScreenState extends State<SettingsPrivacyScreen> {
  UserApiClient get account => widget.account;
  Future<void> Function() get onCurrentSessionRevoked =>
      widget.onCurrentSessionRevoked;
  bool busy = false, confirming = false;
  String? error;
  Future<void> logoutAll() async {
    if (busy || confirming) return;
    setState(() => confirming = true);
    final accepted = await showLcConfirmSheet(
      context,
      title: 'Đăng xuất tất cả thiết bị?',
      message: '',
      leading: const LcBadgeTile(icon: PhosphorIconsRegular.signOut),
      points: const [
        (
          PhosphorIconsRegular.deviceMobile,
          'Mọi phiên bị thu hồi, kể cả máy này',
        ),
        (PhosphorIconsRegular.user, 'Tài khoản vẫn được ghi nhớ trên máy'),
      ],
      confirmLabel: 'Đăng xuất tất cả',
      confirmKey: const Key('confirm_logout_all'),
      danger: true,
    );
    if (!mounted) return;
    setState(() => confirming = false);
    if (accepted != true) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await account.logoutAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã đăng xuất các phiên của tài khoản.'),
          ),
        );
      }
    } catch (e) {
      if (mounted && account.isCurrent) setState(() => error = userError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _appearance(LcTokens t) {
    final controller = ThemeScope.maybeOf(context);
    final mode = controller?.value ?? ThemeMode.system;
    Widget option(ThemeMode value, IconData icon, String label) {
      final selected = mode == value;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Material(
            color: selected ? t.accentSoft : t.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(LcTokens.rControl),
              side: BorderSide(
                color: selected ? t.accent : t.line,
                width: selected ? 2 : 1,
              ),
            ),
            child: InkWell(
              key: Key('theme_${value.name}'),
              borderRadius: BorderRadius.circular(LcTokens.rControl),
              onTap: controller == null
                  ? null
                  : () async {
                      await controller.select(value);
                      if (mounted) setState(() {});
                    },
              child: Semantics(
                selected: selected,
                button: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Column(
                    children: [
                      Icon(icon, color: selected ? t.accent : t.text2),
                      const SizedBox(height: 6),
                      Text(
                        label,
                        style: LcType.label.copyWith(
                          color: selected ? t.accent : t.text,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          option(ThemeMode.light, PhosphorIconsRegular.sun, 'Sáng'),
          option(ThemeMode.dark, PhosphorIconsRegular.moon, 'Tối'),
          option(
            ThemeMode.system,
            PhosphorIconsRegular.deviceMobile,
            'Theo máy',
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: t.bg,
        appBar: const LcTopBar(title: 'Cài đặt và quyền riêng tư'),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const LcSectionLabel('Giao diện'),
            _appearance(t),
            const SizedBox(height: 20),
            const LcSectionLabel('Quyền riêng tư và kết nối'),
            LcListCard(
              children: [
                LcListRow(
                  key: const Key('discovery_privacy_settings'),
                  icon: PhosphorIconsRegular.users,
                  title: 'Quyền riêng tư kết bạn',
                  subtitle: 'Gợi ý kết bạn và bạn chung',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => DiscoveryPrivacyScreen(api: account),
                    ),
                  ),
                ),
                LcListRow(
                  key: const Key('blocked_users_settings'),
                  icon: PhosphorIconsRegular.prohibit,
                  title: 'Người dùng đã chặn',
                  subtitle: 'Xem và bỏ chặn tài khoản',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => FriendsScreen(
                        api: account,
                        initialTab: 4,
                        singleTab: true,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const LcSectionLabel('Bảo mật tài khoản'),
            LcListCard(
              children: [
                if (account.coordinator != null)
                  LcListRow(
                    key: const Key('change_password_settings'),
                    icon: PhosphorIconsRegular.password,
                    title: 'Đổi mật khẩu',
                    subtitle: 'Các phiên cũ sẽ bị đăng xuất',
                    onTap: busy || confirming
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  ChangePasswordScreen(account: account),
                            ),
                          ),
                  ),
                LcListRow(
                  key: const Key('login_history_settings'),
                  icon: PhosphorIconsRegular.clockCounterClockwise,
                  title: 'Lịch sử đăng nhập',
                  subtitle: 'Phiên và thiết bị của bạn',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => LoginHistoryScreen(
                        api: LoginHistoryApi(account),
                        onCurrentSessionRevoked: onCurrentSessionRevoked,
                      ),
                    ),
                  ),
                ),
                if (account.coordinator != null)
                  LcListRow(
                    key: const Key('logout_all_settings'),
                    icon: PhosphorIconsRegular.signOut,
                    title: 'Đăng xuất tất cả thiết bị',
                    subtitle: busy
                        ? 'Đang thu hồi các phiên…'
                        : 'Gồm cả thiết bị này',
                    danger: true,
                    onTap: busy || confirming ? null : logoutAll,
                  ),
              ],
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              LcNotice(
                tone: LcTone.danger,
                icon: PhosphorIconsFill.warningCircle,
                message: error!,
              ),
            ],
            if (busy)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(color: t.accent),
              ),
          ],
        ),
      ),
    );
  }
}
