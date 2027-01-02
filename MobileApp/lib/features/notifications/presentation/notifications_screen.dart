import '../../../core/widgets/user_avatar.dart';
import '../../../core/utils/paginated_rows.dart';
import 'notification_labels.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../data/notification_api.dart';
import '../../users/data/user_api_client.dart';
import '../../users/presentation/username_profile_screen.dart';

Future<Map<String, dynamic>?> openNotification(
  BuildContext context,
  NotificationApi api,
  Map<String, dynamic> item,
) async {
  Map<String, dynamic>? read;
  try {
    final id = item['id'] ?? item['notificationId'];
    if (id is! String) return null;
    read = await api.read(id);
    final actor = item['actor'] as Map<String, dynamic>?;
    final actorId = actor?['id'] ?? item['actorId'];
    final data = item['data'] as Map<String, dynamic>?;
    final requestId = data?['friendRequestId'] ?? item['friendRequestId'];
    if (actorId is! String || requestId is! String) {
      throw const FormatException('Unavailable target');
    }
    final request = await api.user.request(
      'GET',
      'friend-requests/${Uri.encodeComponent(requestId)}',
    );
    if (request['status'] == 'CANCELLED' || request['status'] == 'REJECTED') {
      throw const FormatException('Unavailable request');
    }
    final profile = await api.user.request(
      'GET',
      'profiles/${Uri.encodeComponent(actorId)}',
    );
    if (!context.mounted) return read;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UsernameProfileScreen(
          username: profile['username'] as String,
          api: api.user,
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Nội dung này không còn khả dụng hoặc chưa thể tải. Vui lòng thử lại.',
          ),
        ),
      );
    }
  }
  return read;
}

class NotificationsScreen extends StatefulWidget {
  final NotificationApi api;
  final VoidCallback onChanged;

  /// Opens a direct chat with the actor of an accepted request.
  final void Function(String peerId)? onMessage;
  const NotificationsScreen({
    super.key,
    required this.api,
    required this.onChanged,
    this.onMessage,
  });
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final List<Map<String, dynamic>> items = [];
  final ScrollController scroll = ScrollController();
  String? nextCursor, error, seenPending;
  bool loading = false, hasMore = true;
  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      if (scroll.position.extentAfter < 240 && items.isNotEmpty) load();
    });
    load(reset: true);
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> acknowledge(String marker) async {
    try {
      await widget.api.seen(marker);
      if (seenPending == marker) seenPending = null;
      widget.onChanged();
    } catch (e) {
      if (mounted) {
        setState(
          () =>
              error = 'Chưa cập nhật trạng thái đã xem. Kéo xuống để thử lại.',
        );
      }
    }
  }

  Future<void> load({bool reset = false, bool markSeen = true}) async {
    if (loading || (!reset && !hasMore)) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final page = await widget.api.list(reset ? null : nextCursor);
      if (!mounted) return;
      final incoming = (page['items'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      setState(() {
        if (reset) items.clear();
        final merged = mergeUniqueRows(items, incoming);
        items
          ..clear()
          ..addAll(merged);
        nextCursor = page['pageInfo']['nextCursor'] as String?;
        hasMore = page['pageInfo']['hasMore'] == true;
      });
      if (reset && markSeen && page['seenCursor'] is String) {
        seenPending = page['seenCursor'] as String;
        final marker = seenPending!;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) acknowledge(marker);
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = userError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> tap(Map<String, dynamic> item) async {
    final read = await openNotification(context, widget.api, item);
    if (!mounted) return;
    // Refresh only the tapped read state; retain older pages and their cursor.
    if (read != null) {
      setState(() {
        item['isRead'] = read['isRead'] == true || read['readAt'] != null;
      });
    }
    widget.onChanged();
  }

  /// Local outcome of inline accept/decline, keyed by notification id.
  final Map<String, String> _answered = {};
  final Set<String> _answering = {};

  Future<void> _answer(Map<String, dynamic> item, bool accept) async {
    final id = (item['id'] ?? item['notificationId']) as String?;
    final data = item['data'] as Map<String, dynamic>?;
    final requestId = data?['friendRequestId'] ?? item['friendRequestId'];
    if (id == null || requestId is! String || _answering.contains(id)) return;
    setState(() => _answering.add(id));
    try {
      await widget.api.user.request(
        'POST',
        'friend-requests/${Uri.encodeComponent(requestId)}/${accept ? 'accept' : 'reject'}',
      );
      if (!mounted) return;
      setState(() {
        _answered[id] = accept ? 'Đã chấp nhận lời mời' : 'Đã từ chối lời mời';
        item['isRead'] = true;
      });
      try {
        await widget.api.read(id);
      } catch (_) {}
      widget.onChanged();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userError(e))));
      }
    } finally {
      if (mounted) setState(() => _answering.remove(id));
    }
  }

  static DateTime? _date(Object? ts) =>
      ts is String ? DateTime.tryParse(ts)?.toLocal() : null;

  String _group(Map<String, dynamic> item) {
    final d = _date(item['createdAt']);
    if (d == null) return 'Trước đó';
    final now = DateTime.now();
    final day = DateTime(d.year, d.month, d.day);
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    return diff == 0
        ? 'Hôm nay'
        : diff == 1
        ? 'Hôm qua'
        : 'Trước đó';
  }

  Widget _card(Map<String, dynamic> item) {
    final t = context.lc;
    final actor = item['actor'] is Map
        ? Map<String, dynamic>.from(item['actor'] as Map)
        : null;
    final label = notificationActorLabel(actor);
    final unread = item['isRead'] != true;
    final received = item['type'] == 'FRIEND_REQUEST_RECEIVED';
    final id = (item['id'] ?? item['notificationId']) as String?;
    final data = item['data'] as Map<String, dynamic>?;
    final requestId = data?['friendRequestId'] ?? item['friendRequestId'];
    final actorId = actor?['id'] ?? item['actorId'];
    final answered = id == null ? null : _answered[id];
    final busy = id != null && _answering.contains(id);
    final actions = <Widget>[];
    if (received && unread && requestId is String && answered == null) {
      actions.addAll([
        Expanded(
          child: LcButton(
            label: 'Chấp nhận',
            height: 38,
            onPressed: busy ? null : () => _answer(item, true),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: LcButton(
            label: 'Từ chối',
            kind: LcButtonKind.neutral,
            height: 38,
            onPressed: busy ? null : () => _answer(item, false),
          ),
        ),
      ]);
    } else if (!received && widget.onMessage != null && actorId is String) {
      actions.add(
        Expanded(
          child: LcButton(
            label: 'Nhắn tin cho $label',
            icon: PhosphorIconsRegular.chatCircle,
            kind: LcButtonKind.neutral,
            height: 38,
            onPressed: () => widget.onMessage!(actorId),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: unread ? t.accentSoft : t.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LcTokens.rCard),
          side: BorderSide(color: unread ? Colors.transparent : t.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
              leading: UserAvatar(
                avatarUrl: actor?['avatarUrl'] as String?,
                displayName: label,
                size: 44,
              ),
              title: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: label,
                      style: LcType.bodyStrong.copyWith(color: t.text),
                    ),
                    TextSpan(
                      text: received
                          ? ' đã gửi lời mời kết bạn.'
                          : ' đã chấp nhận lời mời kết bạn.',
                    ),
                  ],
                ),
                style: LcType.body.copyWith(color: t.text),
              ),
              subtitle: Text(
                answered ?? localNotificationTime(item['createdAt']),
                style: LcType.caption.copyWith(
                  color: answered == null ? t.text2 : t.success,
                ),
              ),
              trailing: unread
                  ? Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: t.accent,
                        shape: BoxShape.circle,
                      ),
                    )
                  : null,
              onTap: () => tap(item),
            ),
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                child: Row(children: actions),
              )
            else
              const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final children = <Widget>[];
    String? group;
    for (final item in items) {
      final g = _group(item);
      if (g != group) {
        group = g;
        children.add(
          Padding(
            padding: EdgeInsets.only(top: children.isEmpty ? 0 : 8, bottom: 8),
            child: Text(g, style: LcType.label.copyWith(color: t.text2)),
          ),
        );
      }
      children.add(_card(item));
    }
    return Scaffold(
      backgroundColor: t.bg,
      appBar: const LcTopBar(title: 'Thông báo'),
      body: RefreshIndicator(
        color: t.accent,
        onRefresh: () => load(reset: true),
        child: ListView(
          controller: scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: LcNotice(
                  tone: LcTone.danger,
                  icon: PhosphorIconsFill.warningCircle,
                  message: error!,
                  actions: [
                    TextButton(
                      onPressed: () => load(reset: true),
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            if (items.isEmpty && !loading && error == null)
              const Padding(
                padding: EdgeInsets.only(top: 64),
                child: LcEmptyState(
                  framed: true,
                  icon: PhosphorIconsRegular.bell,
                  title: 'Chưa có thông báo nào',
                  message: 'Lời mời kết bạn và hoạt động mới sẽ hiện ở đây.',
                ),
              ),
            ...children,
            if (loading)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: CircularProgressIndicator(color: t.accent),
                ),
              ),
            if (hasMore && !loading && items.isNotEmpty)
              LcButton(
                label: 'Xem thêm',
                kind: LcButtonKind.tonal,
                onPressed: () => load(),
              ),
          ],
        ),
      ),
    );
  }
}
