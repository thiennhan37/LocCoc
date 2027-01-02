import '../../auth/presentation/widgets/session_boundary.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/custom_text_field.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../../core/widgets/user_avatar.dart';
import 'package:flutter/services.dart';
import '../../auth/data/services/google_sign_in_service.dart';
import '../../auth/data/services/auth_api_client.dart';
import '../../auth/presentation/screens/auth_screen.dart';
import '../../auth/presentation/widgets/logout_session_dialog.dart';
import '../../auth/domain/models/auth_session.dart';
import '../../home/presentation/screens/home_screen.dart';
import '../data/user_api_client.dart';
import 'profile_link_session.dart';

class ProfileGate extends StatefulWidget {
  final AuthSession session;
  final GoogleAuthService authService;
  final UserApiClient? userApi;
  final bool allowMetadataCacheFailure;
  final Widget Function(UserApiClient api, Map<String, dynamic> profile)?
  completedBuilder;
  const ProfileGate({
    super.key,
    required this.session,
    required this.authService,
    this.userApi,
    this.allowMetadataCacheFailure = false,
    this.completedBuilder,
  });
  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  late final api =
      widget.userApi ??
      UserApiClient(
        auth: widget.authService.apiClient,
        session: widget.session,
        onSessionChanged: widget.authService.updateSession,
        refreshSession: widget.authService.refreshSession,
        coordinator: widget.authService,
      );
  final username = TextEditingController();
  final displayName = TextEditingController();
  final form = GlobalKey<FormState>();
  Map<String, dynamic>? profile;
  String? error;
  bool loading = true;
  bool saving = false;
  bool leaving = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    username.dispose();
    displayName.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final p = await api.me();
      if (!p.containsKey('username') || p['id'] != widget.session.user.id) {
        throw const FormatException('Invalid profile');
      }
      try {
        await widget.authService.vault.profile(
          api.session.user.id,
          p,
          isCurrent: () => api.isCurrent,
        );
      } catch (_) {
        if (!widget.allowMetadataCacheFailure) rethrow;
        // Strictly acknowledged replacement only; SessionBoundary shows a warning.
      }
      if (!mounted || !api.isCurrent) return;
      setState(() {
        profile = p;
        displayName.text = p['displayName'] as String? ?? '';
      });
      if (p['username'] != null) {
        ProfileLinkScope.maybeOf(context)?.attach(api, widget.authService, p);
      }
    } catch (e) {
      if (mounted) setState(() => error = userError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> save() async {
    if (saving || !(form.currentState?.validate() ?? false)) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await api.claim(username.text, displayName.text);
      await load();
    } catch (e) {
      if (e is AuthApiException && e.code == 'USERNAME_ALREADY_SET') {
        await load();
      } else if (mounted) {
        setState(() => error = userError(e));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => SessionBoundary(
    auth: widget.authService,
    api: api,
    child: _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    if (!loading && profile?['username'] != null) {
      if (widget.completedBuilder != null) {
        return widget.completedBuilder!(api, profile!);
      }
      return HomeScreen(
        session: api.session,
        googleAuthService: widget.authService,
        profile: profile,
        userApi: api,
      );
    }
    final t = context.lc;
    final logout = IconButton(
      key: const Key('onboarding_logout'),
      tooltip: 'Đăng xuất',
      icon: Icon(PhosphorIconsRegular.signOut, color: t.text),
      onPressed: saving || leaving
          ? null
          : () async {
              setState(() => leaving = true);
              try {
                final retain = await chooseLogoutRetention(
                  context,
                  widget.authService,
                  api.session,
                );
                if (retain == null || !mounted) return;
                if (retain) {
                  await widget.authService.leaveRetainingSession(api.session);
                } else {
                  await widget.authService.signOut(session: api.session);
                }
                api.invalidate();
                if (context.mounted) {
                  ProfileLinkScope.maybeOf(context)?.clear();
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(
                      builder: (_) => AuthScreen(
                        googleAuthService: widget.authService,
                        autoRestore: false,
                      ),
                    ),
                    (_) => false,
                  );
                }
              } catch (e) {
                if (mounted) setState(() => error = userError(e));
              } finally {
                if (mounted) setState(() => leaving = false);
              }
            },
    );
    final name = displayName.text.trim().isEmpty
        ? (api.session.user.email ?? '')
        : displayName.text.trim();
    if (loading || profile == null) {
      return LcFormScaffold(
        title: 'Hoàn tất hồ sơ',
        showBack: false,
        trailing: logout,
        body: loading
            ? Padding(
                padding: const EdgeInsets.only(top: 120),
                child: Center(
                  child: CircularProgressIndicator(color: t.accent),
                ),
              )
            : LcEmptyState(
                icon: PhosphorIconsRegular.userCircle,
                title: 'Chưa tải được hồ sơ',
                message: error ?? 'Không thể tải hồ sơ.',
                actions: [
                  LcButton(label: 'Thử lại', expand: false, onPressed: load),
                ],
              ),
      );
    }
    return Form(
      key: form,
      child: LcFormScaffold(
        title: 'Hoàn tất hồ sơ',
        showBack: false,
        trailing: logout,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Center(
              child: Container(
                width: 96,
                height: 96,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: t.accentSoft,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  UserAvatar.initials(name),
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    color: t.accent,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Chọn username của bạn',
              textAlign: TextAlign.center,
              style: LcType.contentTitle.copyWith(color: t.text),
            ),
            const SizedBox(height: 8),
            Text(
              'Username chỉ được đặt một lần. Chữ hoa sẽ tự chuyển thành chữ thường.',
              textAlign: TextAlign.center,
              style: LcType.body.copyWith(color: t.text2, fontSize: 14),
            ),
            const SizedBox(height: 28),
            CustomTextField(
              key: const Key('username'),
              label: 'Username',
              hint: 'vd: tuananh_99',
              controller: username,
              prefixIcon: PhosphorIconsRegular.at,
              helper: '2–30 ký tự a–z, 0–9 và dấu _',
              validator: (v) =>
                  RegExp(
                    r'^[a-z0-9_]{2,30}$',
                  ).hasMatch((v ?? '').trim().toLowerCase())
                  ? null
                  : 'Chỉ dùng a–z, 0–9 và dấu _, từ 2 đến 30 ký tự',
            ),
            const SizedBox(height: 16),
            CustomTextField(
              label: 'Tên hiển thị',
              hint: 'Tên bạn bè sẽ thấy',
              controller: displayName,
              prefixIcon: PhosphorIconsRegular.user,
              inputFormatters: [LengthLimitingTextInputFormatter(255)],
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => save(),
            ),
            if (error != null) ...[
              const SizedBox(height: 20),
              LcNotice(
                tone: LcTone.danger,
                icon: PhosphorIconsFill.warningCircle,
                message: error!,
              ),
            ],
          ],
        ),
        footer: LcButton(
          label: 'Lưu username',
          loading: saving,
          onPressed: saving ? null : save,
        ),
      ),
    );
  }
}
