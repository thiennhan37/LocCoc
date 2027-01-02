import 'package:mobile_app/core/theme/lc_tokens.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../core/widgets/user_cover.dart';
import '../../../core/widgets/full_screen_image_viewer.dart';
import 'mutual_friends.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import 'social_confirm.dart';
import '../../auth/data/services/auth_api_client.dart';
import '../data/user_api_client.dart';

class UsernameProfileScreen extends StatefulWidget {
  final String username;
  final UserApiClient api;

  /// Opens a direct chat with a friend; the Nhắn tin button shows only when
  /// the host can start one.
  final void Function(Map<String, dynamic> profile)? onMessage;
  const UsernameProfileScreen({
    super.key,
    required this.username,
    required this.api,
    this.onMessage,
  });
  @override
  State<UsernameProfileScreen> createState() => _UsernameProfileScreenState();
}

class _UsernameProfileScreenState extends State<UsernameProfileScreen> {
  Map<String, dynamic>? profile;
  String? error;
  bool loading = true;
  bool busy = false;
  int loadVersion = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final version = ++loadVersion;
    final epoch = widget.api.discoveryEpoch;
    try {
      final result = await widget.api.request(
        'GET',
        'profiles/by-username/${Uri.encodeComponent(widget.username)}',
      );
      if (mounted &&
          version == loadVersion &&
          epoch == widget.api.discoveryEpoch) {
        setState(() {
          profile = result;
          loading = false;
          error = null;
        });
      }
    } catch (e) {
      if (mounted &&
          version == loadVersion &&
          epoch == widget.api.discoveryEpoch) {
        setState(() {
          profile = null;
          loading = false;
          error = userError(e);
        });
      }
    }
  }

  Future<void> act(String action) async {
    if (busy || profile == null) return;
    loadVersion++;
    setState(() => busy = true);
    String? message;
    try {
      if (action == 'send') {
        await widget.api.request(
          'POST',
          'friend-requests',
          body: {'receiverId': profile!['id']},
        );
      } else {
        final id = profile!['friendRequestId'];
        if (id is! String) throw const FormatException('Missing request');
        await widget.api.request(
          'POST',
          'friend-requests/${Uri.encodeComponent(id)}/$action',
        );
      }
    } catch (e) {
      message = e is AuthApiException && e.statusCode == 409
          ? 'Trạng thái đã thay đổi. Hồ sơ đã được làm mới.'
          : userError(e);
    }
    await load();
    if (!mounted) return;
    setState(() => busy = false);
    if (message != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _confirmAndAct(String type) async {
    if (busy || profile == null) return;
    final targetId = profile!['id'];
    if (targetId is! String) return;
    final isBlock = type == 'block';
    final accepted = isBlock
        ? await confirmBlockPeer(context, profile!)
        : await confirmUnfriendPeer(context, profile!);
    if (accepted != true || !mounted || busy) return;
    loadVersion++;
    setState(() => busy = true);
    if (isBlock) {
      try {
        await widget.api.request(
          'PUT',
          'blocks/${Uri.encodeComponent(targetId)}',
        );
        if (!mounted) return;
        final messenger = ScaffoldMessenger.maybeOf(context);
        final navigator = Navigator.of(context);
        if (navigator.canPop()) {
          navigator.pop(true);
          messenger?.showSnackBar(
            const SnackBar(content: Text('Đã chặn người dùng.')),
          );
          return;
        }
        setState(() {
          profile = null;
          busy = false;
          error = 'Bạn đã chặn người dùng này.';
        });
      } catch (e) {
        await load();
        if (!mounted) return;
        setState(() => busy = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userError(e))));
      }
      return;
    }
    String? message;
    try {
      await widget.api.request(
        'DELETE',
        'friends/${Uri.encodeComponent(targetId)}',
      );
    } catch (e) {
      message = e is AuthApiException && e.statusCode == 409
          ? 'Trạng thái đã thay đổi. Hồ sơ đã được làm mới.'
          : userError(e);
    }
    await load();
    if (!mounted) return;
    setState(() => busy = false);
    if (message != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  String get _name =>
      profile?['displayName'] as String? ??
      profile?['username'] as String? ??
      '';

  String get _status => switch (profile!['relationshipStatus']) {
    'SELF' => 'Đây là hồ sơ mà mọi người nhìn thấy.',
    'FRIENDS' => 'Hai bạn đã là bạn bè trên LocCoc.',
    'OUTGOING_PENDING' => 'Lời mời của bạn đang chờ được chấp nhận.',
    'INCOMING_PENDING' => '$_name muốn kết bạn với bạn.',
    'NONE' => '',
    _ => 'Hãy tải lại hồ sơ để xem trạng thái hiện tại.',
  };

  Widget actions() {
    final state = profile!['relationshipStatus'];
    VoidCallback? guard(VoidCallback f) => busy ? null : f;
    if (state == 'FRIENDS') {
      return Row(
        children: [
          if (widget.onMessage != null) ...[
            Expanded(
              child: LcButton(
                key: const Key('profile_message'),
                label: 'Nhắn tin',
                icon: PhosphorIconsRegular.chatCircle,
                onPressed: guard(() => widget.onMessage!(profile!)),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: LcButton(
              label: 'Bạn bè',
              icon: PhosphorIconsBold.check,
              kind: LcButtonKind.neutral,
              onPressed: guard(() => _confirmAndAct('unfriend')),
            ),
          ),
        ],
      );
    }
    if (state == 'OUTGOING_PENDING') {
      return LcButton(
        label: 'Thu hồi lời mời',
        icon: PhosphorIconsRegular.arrowCounterClockwise,
        kind: LcButtonKind.neutral,
        onPressed: guard(() => act('cancel')),
      );
    }
    if (state == 'INCOMING_PENDING') {
      return Row(
        children: [
          Expanded(
            child: LcButton(
              label: 'Chấp nhận',
              icon: PhosphorIconsBold.check,
              onPressed: guard(() => act('accept')),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: LcButton(
              label: 'Từ chối',
              kind: LcButtonKind.neutral,
              onPressed: guard(() => act('reject')),
            ),
          ),
        ],
      );
    }
    if (state == 'NONE') {
      return LcButton(
        label: 'Kết bạn',
        icon: PhosphorIconsRegular.userPlus,
        onPressed: guard(() => act('send')),
      );
    }
    return const SizedBox.shrink();
  }

  void _viewPeerAvatar() {
    final name =
        profile?['displayName'] as String? ?? profile?['username'] as String?;
    FullScreenImageViewer.open(
      context,
      imageUrl: profile?['avatarUrl'] as String?,
      title: 'Ảnh đại diện',
      subtitle: name,
      emptyMessage: 'Người dùng chưa cập nhật ảnh đại diện.',
    );
  }

  void _viewPeerCover() {
    final name =
        profile?['displayName'] as String? ?? profile?['username'] as String?;
    FullScreenImageViewer.open(
      context,
      imageUrl: profile?['coverUrl'] as String?,
      title: 'Ảnh bìa',
      subtitle: name,
      emptyMessage: 'Người dùng chưa cập nhật ảnh bìa.',
    );
  }

  Widget avatar() => GestureDetector(
    key: const Key('view_peer_avatar'),
    onTap: _viewPeerAvatar,
    child: Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: context.lc.bg, shape: BoxShape.circle),
      child: UserAvatar(
        avatarUrl: profile?['avatarUrl'] as String?,
        displayName: _name,
        size: 104,
        onTap: _viewPeerAvatar,
      ),
    ),
  );

  Widget _header() {
    final t = context.lc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 56),
              child: GestureDetector(
                key: const Key('view_peer_cover'),
                onTap: _viewPeerCover,
                child: UserCover(
                  coverUrl: profile!['coverUrl'] as String?,
                  onTap: _viewPeerCover,
                ),
              ),
            ),
            Positioned(bottom: 0, child: avatar()),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          _name,
          textAlign: TextAlign.center,
          style: LcType.contentTitle.copyWith(color: t.text),
        ),
        const SizedBox(height: 2),
        Text(
          '@${profile!['username']}',
          textAlign: TextAlign.center,
          style: LcType.caption.copyWith(color: t.text2),
        ),
        if (profile!['mutual'] is Map)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Center(
              child: MutualFriendsSummary(
                api: widget.api,
                targetId: profile!['id'] as String,
                peerName: _name,
                evidence: Map<String, dynamic>.from(profile!['mutual'] as Map),
              ),
            ),
          ),
        if (_status.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _status,
              textAlign: TextAlign.center,
              style: LcType.body.copyWith(color: t.text2),
            ),
          ),
        const SizedBox(height: 16),
        actions(),
        if (busy)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(color: t.accent),
          ),
        if (profile!['relationshipStatus'] != 'FRIENDS' &&
            profile!['relationshipStatus'] != 'SELF')
          Container(
            margin: const EdgeInsets.only(top: 20),
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
            decoration: BoxDecoration(
              color: t.surface2,
              borderRadius: BorderRadius.circular(LcTokens.rCard),
            ),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(LcTokens.rControl),
                  ),
                  child: Icon(PhosphorIconsRegular.lockSimple, color: t.text),
                ),
                const SizedBox(height: 14),
                Text(
                  'Khoảnh khắc chỉ dành cho bạn bè',
                  textAlign: TextAlign.center,
                  style: LcType.bodyStrong.copyWith(color: t.text),
                ),
                const SizedBox(height: 4),
                Text(
                  'Khi hai bạn kết nối, ảnh sẽ hiện ở đây.',
                  textAlign: TextAlign.center,
                  style: LcType.caption.copyWith(color: t.text2),
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final showMenu =
        profile != null && profile!['relationshipStatus'] != 'SELF';
    return Scaffold(
      backgroundColor: t.bg,
      appBar: LcTopBar(
        title: 'Trang cá nhân',
        trailing: showMenu
            ? PopupMenuButton<String>(
                key: const Key('profile_more_actions'),
                tooltip: 'Tùy chọn',
                enabled: !busy,
                icon: Icon(PhosphorIconsBold.dotsThree, color: t.text),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(LcTokens.rControl),
                ),
                onSelected: _confirmAndAct,
                itemBuilder: (_) => [
                  if (profile!['relationshipStatus'] == 'FRIENDS')
                    PopupMenuItem(
                      key: const Key('profile_unfriend_action'),
                      value: 'unfriend',
                      child: _menuRow(
                        PhosphorIconsRegular.userMinus,
                        'Hủy kết bạn',
                      ),
                    ),
                  PopupMenuItem(
                    key: const Key('profile_block_action'),
                    value: 'block',
                    child: _menuRow(
                      PhosphorIconsRegular.prohibit,
                      'Chặn',
                      danger: true,
                    ),
                  ),
                ],
              )
            : null,
      ),
      body: loading
          ? Center(child: CircularProgressIndicator(color: t.accent))
          : RefreshIndicator(
              color: t.accent,
              onRefresh: load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: profile == null
                          ? Padding(
                              padding: const EdgeInsets.only(top: 48),
                              child: LcEmptyState(
                                framed: true,
                                icon: PhosphorIconsRegular.userFocus,
                                title: 'Không tìm thấy hồ sơ',
                                message:
                                    error ??
                                    'Người dùng hoặc lời mời này không còn tồn tại.',
                                actions: [
                                  LcButton(
                                    label: 'Thử lại',
                                    icon: PhosphorIconsRegular.arrowClockwise,
                                    expand: false,
                                    onPressed: load,
                                  ),
                                  if (Navigator.of(context).canPop())
                                    LcButton(
                                      label: 'Tìm bạn khác',
                                      icon:
                                          PhosphorIconsRegular.magnifyingGlass,
                                      kind: LcButtonKind.neutral,
                                      expand: false,
                                      onPressed: () =>
                                          Navigator.of(context).maybePop(),
                                    ),
                                ],
                              ),
                            )
                          : _header(),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _menuRow(IconData icon, String label, {bool danger = false}) {
    final t = context.lc;
    final color = danger ? t.danger : t.text;
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Text(label, style: LcType.label.copyWith(color: color)),
      ],
    );
  }
}
