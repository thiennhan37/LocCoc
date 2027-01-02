import 'package:flutter/material.dart';
import '../../../../core/theme/lc_tokens.dart';
import '../../../../core/theme/phosphor_icons.dart';
import '../../../../core/widgets/lc_widgets.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../data/services/google_sign_in_service.dart';
import '../../domain/models/auth_session.dart';

/// null cancels, true retains the server session, false revokes it.
Future<bool?> chooseLogoutRetention(
  BuildContext context,
  GoogleAuthService auth,
  AuthSession session, {
  String? displayName,
  String? avatarUrl,
}) async {
  if (session.accessToken.startsWith('demo-') || !auth.vault.supported) {
    return false;
  }
  if (await auth.hasSavedSession(session.user.id)) return true;
  if (!context.mounted) return null;
  return showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final t = context.lc;
      return SafeArea(
        child: Padding(
          key: const Key('logout_retention_dialog'),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: LcBadgedAvatar(
                  avatar: UserAvatar(
                    avatarUrl: avatarUrl,
                    displayName: displayName ?? session.user.email,
                    size: 64,
                  ),
                  icon: PhosphorIconsBold.signOut,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Lưu phiên đăng nhập?',
                textAlign: TextAlign.center,
                style: LcType.contentTitle.copyWith(color: t.text),
              ),
              const SizedBox(height: 4),
              Text(
                session.user.email ?? session.user.id,
                textAlign: TextAlign.center,
                style: LcType.label.copyWith(color: t.text2),
              ),
              const SizedBox(height: 10),
              Text(
                'Lưu phiên để lần sau vào nhanh trên máy này. '
                'Tài khoản luôn được giữ trong danh sách.',
                textAlign: TextAlign.center,
                style: LcType.body.copyWith(color: t.text2),
              ),
              const SizedBox(height: 18),
              LcButton(
                key: const Key('logout_keep_session'),
                label: 'Lưu phiên và đăng xuất',
                onPressed: () => Navigator.pop(context, true),
              ),
              const SizedBox(height: 10),
              LcButton(
                key: const Key('logout_identity_only'),
                label: 'Đăng xuất, không lưu phiên',
                kind: LcButtonKind.neutral,
                onPressed: () => Navigator.pop(context, false),
              ),
              LcButton(
                key: const Key('logout_cancel'),
                label: 'Hủy',
                kind: LcButtonKind.ghost,
                height: 44,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      );
    },
  );
}
