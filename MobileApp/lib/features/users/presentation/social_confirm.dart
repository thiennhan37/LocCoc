import 'package:flutter/material.dart';

import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../../core/widgets/user_avatar.dart';

/// Confirm sheets shared by the friends list and public profiles
/// (designs 95, 99–101, 104–105). Each resolves to true only when the
/// person taps the confirm button, keyed `confirm_social_action`.
String socialName(Map<String, dynamic> peer) =>
    peer['displayName'] as String? ?? peer['username'] as String? ?? '';

Widget _avatar(Map<String, dynamic> peer) => UserAvatar(
  avatarUrl: peer['avatarUrl'] as String?,
  displayName: socialName(peer),
  size: 64,
);

Future<bool> confirmBlockPeer(
  BuildContext context,
  Map<String, dynamic> peer,
) => showLcConfirmSheet(
  context,
  leading: LcBadgedAvatar(
    avatar: _avatar(peer),
    icon: PhosphorIconsBold.prohibit,
    danger: true,
  ),
  title: 'Chặn ${socialName(peer)}?',
  subtitle: '@${peer['username'] ?? ''}',
  message: '',
  points: const [
    (PhosphorIconsRegular.userMinus, 'Quan hệ bạn bè sẽ bị hủy'),
    (PhosphorIconsRegular.envelopeSimple, 'Lời mời đang chờ sẽ bị hủy'),
  ],
  confirmLabel: 'Chặn ${socialName(peer)}',
  confirmKey: const Key('confirm_social_action'),
  cancelLabel: 'Quay lại',
  danger: true,
);

Future<bool> confirmUnfriendPeer(
  BuildContext context,
  Map<String, dynamic> peer,
) => showLcConfirmSheet(
  context,
  leading: LcBadgedAvatar(
    avatar: _avatar(peer),
    icon: PhosphorIconsBold.userMinus,
  ),
  title: 'Hủy kết bạn với ${socialName(peer)}?',
  subtitle: '@${peer['username'] ?? ''}',
  message: 'Bạn có thể gửi lời mời mới sau này.',
  confirmLabel: 'Hủy kết bạn',
  confirmKey: const Key('confirm_social_action'),
  cancelLabel: 'Quay lại',
);

Future<bool> confirmUnblockPeer(
  BuildContext context,
  Map<String, dynamic> peer,
) => showLcConfirmSheet(
  context,
  leading: LcBadgedAvatar(
    avatar: _avatar(peer),
    icon: PhosphorIconsBold.lockSimpleOpen,
  ),
  title: 'Bỏ chặn ${socialName(peer)}?',
  subtitle: '@${peer['username'] ?? ''}',
  message: 'Người này sẽ tìm thấy hồ sơ và gửi được lời mời kết bạn cho bạn.',
  confirmLabel: 'Bỏ chặn',
  confirmKey: const Key('confirm_social_action'),
  cancelLabel: 'Quay lại',
);
