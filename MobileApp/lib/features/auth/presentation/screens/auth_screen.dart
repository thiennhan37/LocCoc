import 'package:mobile_app/core/theme/lc_tokens.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../core/theme/phosphor_icons.dart';
import '../../../../core/widgets/lc_widgets.dart';
import 'package:flutter/material.dart';

import '../../data/services/auth_api_client.dart';
import '../../data/services/google_sign_in_service.dart';
import '../../domain/models/auth_session.dart';
import '../../data/services/account_vault.dart';
import '../../../users/presentation/profile_gate.dart';
import '../widgets/auth_header.dart';
import 'login_form.dart';

class AuthScreen extends StatefulWidget {
  final GoogleAuthService? googleAuthService;
  final AuthApiClient? authApiClient;
  final ValueChanged<AuthSession>? onLoginSuccess;
  final bool autoRestore;

  const AuthScreen({
    super.key,
    this.googleAuthService,
    this.authApiClient,
    this.onLoginSuccess,
    this.autoRestore = true,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late final GoogleAuthService auth =
      widget.googleAuthService ??
      GoogleAuthService(apiClient: widget.authApiClient);
  List<SavedAccount> accounts = [];
  bool loading = true;
  bool choosing = true;
  String email = '';
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final saved = await auth.vault.list();
      if (!mounted) return;
      setState(() {
        accounts = saved;
      });
      if (widget.autoRestore) {
        final id = await auth.vault.activeId();
        if (id != null) {
          final session = await auth.resume(id);
          if (!mounted) return;
          if (session != null) {
            _complete(session);
            return;
          }
        }
      }
    } catch (_) {
      try {
        final saved = await auth.vault.list();
        if (mounted) setState(() => accounts = saved);
      } catch (_) {}
      if (mounted) {
        setState(
          () => error =
              'Chưa thể khôi phục đăng nhập đã lưu. Bạn có thể đăng nhập lại.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _complete(AuthSession session) {
    if (widget.onLoginSuccess case final callback?) {
      callback(session);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => ProfileGate(session: session, authService: auth),
      ),
      (_) => false,
    );
  }

  Future<void> _select(SavedAccount account) async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (account.canContinue) {
        final session = await auth.resume(account.id);
        if (!mounted) return;
        if (session != null) {
          _complete(session);
          return;
        }
      }
      if (mounted) {
        setState(() {
          email = account.email;
          choosing = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          email = account.email;
          choosing = false;
          error = 'Phiên đã lưu không còn dùng được. Vui lòng đăng nhập lại.';
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget _sheetAvatar(
    SavedAccount account,
    IconData icon, {
    bool danger = false,
  }) => LcBadgedAvatar(
    icon: icon,
    danger: danger,
    avatar: UserAvatar(
      avatarUrl: account.avatarUrl,
      displayName: _name(account),
      size: 72,
    ),
  );

  String _name(SavedAccount a) => a.name ?? a.username ?? a.email;

  Future<void> _remove(SavedAccount account) async {
    final confirmed = await showLcConfirmSheet(
      context,
      leading: _sheetAvatar(account, PhosphorIconsFill.trash, danger: true),
      title: 'Xóa khỏi thiết bị này?',
      subtitle: account.email,
      message:
          'Thông tin đã lưu sẽ bị xóa khỏi máy. Tài khoản LocCoc của bạn vẫn tồn tại.',
      confirmLabel: 'Xóa khỏi thiết bị',
      danger: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await auth.removeSaved(account.id);
      final saved = await auth.vault.list();
      if (mounted) setState(() => accounts = saved);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Chưa thể xóa tài khoản an toàn. Hãy kiểm tra kết nối và thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _removeSession(SavedAccount account) async {
    final confirmed = await showLcConfirmSheet(
      context,
      leading: _sheetAvatar(account, PhosphorIconsFill.lockSimple),
      title: 'Gỡ phiên đăng nhập?',
      subtitle: account.email,
      message:
          'Tài khoản vẫn ở trong danh sách. Lần sau bạn cần nhập lại mật khẩu.',
      confirmLabel: 'Gỡ phiên',
      confirmKey: const Key('confirm_remove_session'),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await auth.removeSavedSession(account.id);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Chưa thể gỡ phiên đăng nhập. Hãy kiểm tra kết nối và thử lại.',
        );
      }
    } finally {
      try {
        final saved = await auth.vault.list();
        if (mounted) setState(() => accounts = saved);
      } catch (_) {}
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _accountOptions(SavedAccount account) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: LcListCard(
          children: [
            if (account.canContinue)
              LcListRow(
                key: ValueKey('remove_session_${account.id}'),
                icon: PhosphorIconsRegular.lockSimpleOpen,
                title: 'Gỡ phiên đăng nhập',
                subtitle: 'Giữ tài khoản, lần sau nhập lại mật khẩu',
                trailing: const SizedBox.shrink(),
                onTap: () => Navigator.pop(context, 'session'),
              ),
            LcListRow(
              key: ValueKey('remove_account_${account.id}'),
              icon: PhosphorIconsRegular.trash,
              title: 'Xóa khỏi thiết bị',
              danger: true,
              trailing: const SizedBox.shrink(),
              onTap: () => Navigator.pop(context, 'remove'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'session') await _removeSession(account);
    if (action == 'remove') await _remove(account);
  }

  Future<void> _backToChooser() async {
    final saved = await auth.vault.list();
    if (mounted) {
      setState(() {
        accounts = saved;
        choosing = true;
        error = null;
      });
    }
  }

  Widget _savedRow(SavedAccount account) {
    final t = context.lc;
    return InkWell(
      key: ValueKey('saved_${account.id}'),
      onTap: () => _select(account),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
        child: Row(
          children: [
            UserAvatar(
              avatarUrl: account.avatarUrl,
              displayName: _name(account),
              size: 48,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _name(account),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LcType.bodyStrong.copyWith(color: t.text),
                  ),
                  if (_name(account) != account.email)
                    Text(
                      account.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LcType.caption.copyWith(color: t.text2),
                    ),
                  const SizedBox(height: 2),
                  Text(
                    account.canContinue
                        ? 'Đã lưu phiên, chạm để vào ngay'
                        : 'Cần nhập lại mật khẩu',
                    style: LcType.caption.copyWith(
                      color: account.canContinue ? t.success : t.text2,
                      fontWeight: account.canContinue
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Tùy chọn tài khoản',
              icon: Icon(PhosphorIconsBold.dotsThree, color: t.text2),
              onPressed: () => _accountOptions(account),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final chooser = choosing && accounts.isNotEmpty;
    SavedAccount? relogin;
    if (!chooser && email.isNotEmpty) {
      for (final a in accounts) {
        if (a.email == email) relogin = a;
      }
    }
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AuthHeader(),
        const SizedBox(height: 24),
        if (error != null) ...[
          LcNotice(
            tone: LcTone.danger,
            icon: PhosphorIconsFill.warningCircle,
            message: error!,
            actions: [
              if (!loading)
                TextButton(onPressed: _load, child: const Text('Thử lại')),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (!loading && !chooser && relogin == null && accounts.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _backToChooser,
              icon: const Icon(PhosphorIconsRegular.arrowLeft, size: 18),
              label: const Text('Tài khoản đã lưu'),
            ),
          ),
      ],
    );
    final Widget body;
    if (loading) {
      body = LcPinnedFooterScroll(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const SizedBox(height: 24),
            Center(child: CircularProgressIndicator(color: t.accent)),
          ],
        ),
        footer: const SizedBox.shrink(),
      );
    } else if (chooser) {
      body = LcPinnedFooterScroll(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Text(
              'Chọn tài khoản',
              style: LcType.barTitle.copyWith(
                color: t.text,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 12),
            LcListCard(children: [for (final a in accounts) _savedRow(a)]),
          ],
        ),
        footer: LcButton(
          label: 'Dùng tài khoản khác',
          icon: PhosphorIconsRegular.userPlus,
          kind: LcButtonKind.tonal,
          onPressed: () => setState(() {
            email = '';
            choosing = false;
            error = null;
          }),
        ),
      );
    } else {
      body = LoginForm(
        key: ValueKey(email),
        header: header,
        initialEmail: email,
        savedAccount: relogin,
        onChangeAccount: accounts.isEmpty ? null : _backToChooser,
        googleAuthService: auth,
        authApiClient: widget.authApiClient,
        onLoginSuccess: widget.onLoginSuccess,
      );
    }
    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(child: body),
    );
  }
}
