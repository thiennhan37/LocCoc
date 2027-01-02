import 'package:mobile_app/core/theme/lc_tokens.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../../core/widgets/user_avatar.dart';
import '../domain/chat_models.dart';
import 'chat_controller.dart';
import 'chat_post_image.dart';
import 'chat_friends_controller.dart';

class ChatInboxScreen extends StatefulWidget {
  final ChatController controller;
  final bool ownsController;
  const ChatInboxScreen({
    super.key,
    required this.controller,
    this.ownsController = false,
  });
  @override
  State<ChatInboxScreen> createState() => _ChatInboxScreenState();
}

class _ChatInboxScreenState extends State<ChatInboxScreen>
    with WidgetsBindingObserver {
  ChatController get c => widget.controller;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.addListener(_changed);
    c.start();
    unawaited(c.loadInbox());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      c.setForeground(state == AppLifecycleState.resumed);
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    c.removeListener(_changed);
    if (widget.ownsController) c.dispose();
    super.dispose();
  }

  Future<void> _open(String id) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatDetailScreen(controller: c, conversationId: id),
      ),
    );
    if (mounted) unawaited(c.loadInbox());
  }

  Future<void> _newChat() async {
    final id = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => ChatFriendPickerScreen(controller: c)),
    );
    if (id != null && mounted) await _open(id);
  }

  Widget _row(BuildContext context, ChatConversation row, bool last) {
    final t = context.lc;
    final unread = row.unreadCount > 0;
    final lastMessage = row.lastMessage;
    final mine = lastMessage != null && lastMessage.senderId == c.accountId;
    final read = mine && lastMessage.sequence <= row.peerLastReadSequence;
    return InkWell(
      onTap: () => _open(row.id),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: t.line)),
        ),
        child: Row(
          children: [
            _PeerAvatar(peer: row.peer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.peer?.displayName ?? 'Người dùng không khả dụng',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LcType.bodyStrong.copyWith(color: t.text),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    row.canInteract
                        ? lastMessage?.text ?? 'Gửi lời chào đầu tiên 👋'
                        : 'Hiện không thể nhắn tin',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LcType.caption.copyWith(
                      color: unread ? t.text : t.text2,
                      fontWeight: unread ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _clock(lastMessage?.createdAt ?? row.updatedAt),
                  style: LcType.caption.copyWith(
                    fontSize: 11,
                    color: unread ? t.accent : t.text3,
                    fontWeight: unread ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
                const SizedBox(height: 6),
                if (unread)
                  Container(
                    constraints: const BoxConstraints(minWidth: 20),
                    height: 20,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t.accent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      row.unreadCount > 99 ? '99+' : '${row.unreadCount}',
                      style: LcType.caption.copyWith(
                        fontSize: 11,
                        color: t.onAccent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else if (mine)
                  Icon(
                    read
                        ? PhosphorIconsRegular.checks
                        : PhosphorIconsRegular.check,
                    size: 16,
                    color: read ? t.accent : t.text3,
                  )
                else
                  const SizedBox(height: 16),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final rows = c.conversations.toList();
    return Scaffold(
      backgroundColor: t.bg,
      appBar: LcTopBar(
        title: 'Tin nhắn',
        trailing: LcCircleButton(
          tooltip: 'Trò chuyện mới',
          icon: PhosphorIconsRegular.notePencil,
          size: 40,
          onPressed: c.expired ? null : _newChat,
        ),
      ),
      body: Column(
        children: [
          _ConnectionBanner(controller: c),
          if (c.inboxLoading) LinearProgressIndicator(color: t.accent),
          if (c.error != null) _ErrorNotice(c.error!, () => c.loadInbox()),
          Expanded(
            child: RefreshIndicator(
              color: t.accent,
              onRefresh: () => c.loadInbox(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  if (rows.isEmpty && !c.inboxLoading && c.error == null)
                    _EmptyState(
                      icon: PhosphorIconsRegular.chatsCircle,
                      title: 'Bắt đầu một cuộc trò chuyện',
                      subtitle: 'Chọn một người bạn và gửi lời chào đầu tiên.',
                      action: c.expired
                          ? null
                          : LcButton(
                              label: 'Trò chuyện mới',
                              icon: PhosphorIconsRegular.notePencil,
                              expand: false,
                              onPressed: _newChat,
                            ),
                    ),
                  if (rows.isNotEmpty)
                    Material(
                      color: t.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(LcTokens.rCard),
                        side: BorderSide(color: t.line),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (var i = 0; i < rows.length; i++)
                            _row(context, rows[i], i == rows.length - 1),
                        ],
                      ),
                    ),
                  if (c.nextCursor != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: LcButton(
                        label: 'Xem thêm hội thoại',
                        kind: LcButtonKind.tonal,
                        onPressed: c.inboxLoading
                            ? null
                            : () => c.loadInbox(more: true),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ChatFriendPickerScreen extends StatefulWidget {
  final ChatController controller;
  const ChatFriendPickerScreen({super.key, required this.controller});
  @override
  State<ChatFriendPickerScreen> createState() => _ChatFriendPickerScreenState();
}

class _ChatFriendPickerScreenState extends State<ChatFriendPickerScreen> {
  final input = TextEditingController();
  late final ChatFriendsController friends = ChatFriendsController(
    widget.controller.api,
  );
  String? error, busy;
  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    friends.addListener(_changed);
    unawaited(friends.load());
  }

  @override
  void dispose() {
    friends.removeListener(_changed);
    friends.dispose();
    input.dispose();
    super.dispose();
  }

  Future<void> _choose(ChatPeer peer) async {
    if (busy != null) return;
    setState(() => busy = peer.id);
    final result = await widget.controller.openDirect(peer.id);
    if (!mounted) return;
    if (result != null) {
      Navigator.of(context).pop(result.id);
    } else {
      setState(() {
        busy = null;
        error = widget.controller.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final raw = input.text.trim();
    final query = raw.toLowerCase();
    final matches = friends.matching(query).toList();
    return Scaffold(
      backgroundColor: t.bg,
      appBar: const LcTopBar(title: 'Trò chuyện mới'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: input,
              onChanged: (_) => setState(() {}),
              style: LcType.body.copyWith(color: t.text),
              decoration: InputDecoration(
                hintText: 'Tìm trong danh sách bạn bè',
                prefixIcon: const Icon(PhosphorIconsRegular.magnifyingGlass),
                suffixIcon: raw.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xóa tìm kiếm',
                        onPressed: () => setState(input.clear),
                        icon: const Icon(PhosphorIconsFill.xCircle),
                      ),
              ),
            ),
          ),
          if (friends.loading) LinearProgressIndicator(color: t.accent),
          if (error != null || friends.error != null)
            _ErrorNotice(error ?? friends.error!, () => friends.load()),
          Expanded(
            child: RefreshIndicator(
              color: t.accent,
              onRefresh: () => friends.load(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  if (!friends.loading && matches.isEmpty)
                    _EmptyState(
                      icon: query.isEmpty
                          ? PhosphorIconsRegular.users
                          : PhosphorIconsRegular.userFocus,
                      title: query.isEmpty
                          ? 'Chưa có bạn bè'
                          : 'Không có bạn nào tên “$raw”',
                      subtitle: query.isEmpty
                          ? 'Kết bạn để bắt đầu trò chuyện riêng tư.'
                          : 'Thử tên khác hoặc tìm theo @username.',
                      action: query.isEmpty
                          ? null
                          : LcButton(
                              label: 'Xóa từ khóa',
                              icon: PhosphorIconsRegular.x,
                              kind: LcButtonKind.tonal,
                              expand: false,
                              onPressed: () => setState(input.clear),
                            ),
                    ),
                  if (matches.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '${matches.length}${friends.hasMore && query.isEmpty ? '+' : ''} người bạn',
                        style: LcType.caption.copyWith(color: t.text2),
                      ),
                    ),
                  if (matches.isNotEmpty)
                    Material(
                      color: t.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(LcTokens.rCard),
                        side: BorderSide(color: t.line),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (var i = 0; i < matches.length; i++)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                border: i == matches.length - 1
                                    ? null
                                    : Border(bottom: BorderSide(color: t.line)),
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 4,
                                ),
                                leading: _PeerAvatar(peer: matches[i]),
                                title: Text(
                                  matches[i].displayName,
                                  style: LcType.bodyStrong.copyWith(
                                    color: t.text,
                                  ),
                                ),
                                subtitle: Text(
                                  '@${matches[i].username}',
                                  style: LcType.caption.copyWith(
                                    color: t.text2,
                                  ),
                                ),
                                trailing: busy == matches[i].id
                                    ? SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: t.accent,
                                        ),
                                      )
                                    : Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: t.accentSoft,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          PhosphorIconsRegular.chatCircle,
                                          size: 18,
                                          color: t.accent,
                                        ),
                                      ),
                                onTap: busy == null
                                    ? () => _choose(matches[i])
                                    : null,
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (friends.hasMore)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: LcButton(
                        label: 'Tải thêm bạn bè',
                        kind: LcButtonKind.tonal,
                        onPressed: friends.loading
                            ? null
                            : () => friends.load(more: true),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ChatDetailScreen extends StatefulWidget {
  final ChatController controller;
  final String conversationId;
  final ChatPostAttachment? postAttachment;
  const ChatDetailScreen({
    super.key,
    required this.controller,
    required this.conversationId,
    this.postAttachment,
  });
  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen>
    with WidgetsBindingObserver {
  final input = TextEditingController();
  final scroll = ScrollController();
  ChatController get c => widget.controller;
  String get id => widget.conversationId;
  int count = 0;
  String? _lastMessageKey;
  ChatPostAttachment? _pendingPost;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    input.text = c.draft(id);
    _pendingPost = widget.postAttachment;
    c.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(c.open(id));
    });
  }

  void _changed() {
    if (!mounted) return;
    final messages = c.messages(id);
    final next = messages.length;
    final tail = messages.isEmpty
        ? null
        : '${messages.last.message.senderId}/${messages.last.message.clientMessageId}';
    final newTail = tail != _lastMessageKey;
    final follow = !scroll.hasClients || scroll.offset < 100;
    final oldOffset = scroll.hasClients ? scroll.offset : 0.0;
    final oldExtent = scroll.hasClients ? scroll.position.maxScrollExtent : 0.0;
    setState(() {});
    if (next > count && newTail) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !scroll.hasClients) return;
        if (follow) {
          unawaited(
            scroll.animateTo(
              0,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
            ),
          );
        } else {
          // The reversed list inserts new bubbles below the current viewport.
          // Compensate their height; loading older bubbles keeps the same offset.
          final delta = scroll.position.maxScrollExtent - oldExtent;
          scroll.jumpTo(
            (oldOffset + delta).clamp(0.0, scroll.position.maxScrollExtent),
          );
        }
      });
    }
    _lastMessageKey = tail;
    count = next;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      c.setForeground(state == AppLifecycleState.resumed);
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    c.setDraft(id, input.text);
    c.closeConversation(id);
    c.removeListener(_changed);
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = input.text;
    if (await c.sendText(text, postAttachment: _pendingPost)) {
      if (mounted) setState(() => _pendingPost = null);
      if (mounted && input.text == text) {
        input.clear();
        c.setDraft(id, '');
      }
      if (mounted && scroll.hasClients) {
        unawaited(
          scroll.animateTo(
            0,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final conversation = c.conversation(id);
    final rows = c.messages(id);
    final enabled = conversation?.canInteract == true && !c.expired;
    final t = context.lc;
    final peer = conversation?.peer;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        titleSpacing: Navigator.of(context).canPop() ? 0 : 16,
        title: Row(
          children: [
            _PeerAvatar(peer: peer, radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    peer?.displayName ?? 'Hội thoại',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LcType.bodyStrong.copyWith(color: t.text),
                  ),
                  if (peer != null && peer.username.isNotEmpty)
                    Text(
                      '@${peer.username}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LcType.caption.copyWith(color: t.text2),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          _ConnectionBanner(controller: c),
          if (c.opening(id)) const LinearProgressIndicator(),
          if (c.error != null) _ErrorNotice(c.error!, () => c.resync(id)),
          if (conversation != null && !conversation.canInteract)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Hiện không thể tiếp tục hội thoại này.',
                textAlign: TextAlign.center,
              ),
            ),
          Expanded(
            child: rows.isEmpty && !c.opening(id)
                ? const SingleChildScrollView(
                    child: _EmptyState(
                      icon: PhosphorIconsRegular.handWaving,
                      title: 'Gửi một lời chào',
                      subtitle: 'Những câu chuyện nhỏ giúp mình gần nhau hơn.',
                    ),
                  )
                : ListView.builder(
                    controller: scroll,
                    reverse: true,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    itemCount: rows.length + (c.hasOlder(id) ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == rows.length) {
                        return Center(
                          child: TextButton(
                            onPressed: c.loadingOlder(id)
                                ? null
                                : () => c.loadOlder(id),
                            child: Text(
                              c.loadingOlder(id)
                                  ? 'Đang tải…'
                                  : 'Tin nhắn trước đó',
                            ),
                          ),
                        );
                      }
                      final position = rows.length - 1 - index;
                      final bubble = rows[position];
                      final m = bubble.message;
                      final mine = m.senderId == c.accountId;
                      final day = _day(m.createdAt);
                      final showDay =
                          position == 0 ||
                          _day(rows[position - 1].message.createdAt) != day;
                      final read =
                          mine &&
                          bubble.status == ChatSendStatus.sent &&
                          m.sequence <=
                              (conversation?.peerLastReadSequence ??
                                  BigInt.zero);
                      return Column(
                        children: [
                          if (showDay)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: t.surface2,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _dayLabel(m.createdAt),
                                  style: LcType.caption.copyWith(
                                    fontSize: 11,
                                    color: t.text2,
                                  ),
                                ),
                              ),
                            ),
                          Align(
                            alignment: mine
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.sizeOf(context).width * .78,
                              ),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 5),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 15,
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  color: mine ? t.accent : t.surface,
                                  border: mine
                                      ? null
                                      : Border.all(color: t.line),
                                  borderRadius: BorderRadius.only(
                                    topLeft: const Radius.circular(18),
                                    topRight: const Radius.circular(18),
                                    bottomLeft: Radius.circular(mine ? 18 : 4),
                                    bottomRight: Radius.circular(mine ? 4 : 18),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (m.postAttachment != null) ...[
                                      ChatPostImage(
                                        identity: m.postAttachment!.mediaKey,
                                        load: () =>
                                            c.postImage(m.postAttachment!),
                                      ),
                                      const SizedBox(height: 8),
                                    ],
                                    Text(
                                      m.text,
                                      style: TextStyle(
                                        color: mine ? t.onAccent : t.text,
                                        fontSize: 15,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Align(
                            alignment: mine
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Padding(
                              padding: const EdgeInsets.only(
                                bottom: 10,
                                left: 4,
                                right: 4,
                              ),
                              child: bubble.status == ChatSendStatus.failed
                                  ? TextButton(
                                      onPressed: enabled
                                          ? () => c.retry(id, m.clientMessageId)
                                          : null,
                                      child: const Text(
                                        'Chưa xác nhận · Thử lại',
                                        style: TextStyle(fontSize: 11),
                                      ),
                                    )
                                  : Text(
                                      bubble.status == ChatSendStatus.pending
                                          ? 'Đang gửi…'
                                          : '${_clock(m.createdAt)}${mine ? ' · ${read ? 'Đã đọc' : 'Đã gửi'}' : ''}',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: context.lc.text3,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
          if (_pendingPost != null)
            Container(
              key: const Key('chat-post-preview'),
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: t.surface2,
                borderRadius: BorderRadius.circular(LcTokens.rControl),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: ChatPostImage(
                        identity: _pendingPost!.mediaKey,
                        load: () => c.postImage(_pendingPost!, preview: true),
                        preview: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Trả lời khoảnh khắc',
                      style: LcType.bodyStrong.copyWith(color: t.text),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Bỏ đính kèm',
                    onPressed: () => setState(() => _pendingPost = null),
                    icon: Icon(PhosphorIconsBold.x, size: 18, color: t.text2),
                  ),
                ],
              ),
            ),
          if (c.isTyping(id))
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                child: Text(
                  'Đang nhập…',
                  style: TextStyle(
                    color: context.lc.text2,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Container(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: input.text.trim().isNotEmpty ? t.accent : t.line,
                    width: input.text.trim().isNotEmpty ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('chat-composer'),
                        controller: input,
                        enabled: enabled,
                        minLines: 1,
                        maxLines: 5,
                        textCapitalization: TextCapitalization.sentences,
                        style: LcType.body.copyWith(color: t.text),
                        onChanged: (value) {
                          c.setDraft(id, value);
                          c.sendTyping(id, value.trim().isNotEmpty);
                          setState(() {});
                        },
                        decoration: const InputDecoration(
                          hintText: 'Viết tin nhắn…',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                        ),
                      ),
                    ),
                    IconButton.filled(
                      key: const Key('chat-send'),
                      tooltip: 'Gửi tin nhắn',
                      style: IconButton.styleFrom(
                        backgroundColor: t.accent,
                        foregroundColor: t.onAccent,
                        disabledBackgroundColor: t.surface2,
                        disabledForegroundColor: t.text3,
                      ),
                      onPressed: enabled && input.text.trim().isNotEmpty
                          ? _send
                          : null,
                      icon: const Icon(PhosphorIconsBold.arrowUp, size: 20),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PeerAvatar extends StatelessWidget {
  final ChatPeer? peer;
  final double radius;
  const _PeerAvatar({required this.peer, this.radius = 24});
  @override
  Widget build(BuildContext context) => UserAvatar(
    avatarUrl: peer?.avatarUrl,
    displayName: peer?.displayName,
    size: radius * 2,
  );
}

class _ConnectionBanner extends StatelessWidget {
  final ChatController controller;
  const _ConnectionBanner({required this.controller});
  @override
  Widget build(BuildContext context) => controller.connected
      ? const SizedBox.shrink()
      : Container(
          width: double.infinity,
          color: context.lc.accentSoft,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(
            children: [
              Icon(
                PhosphorIconsRegular.wifiSlash,
                size: 16,
                color: context.lc.accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  controller.expired
                      ? 'Phiên chat đã kết thúc. Hãy đăng nhập lại.'
                      : 'Đang kết nối lại · bản nháp vẫn được giữ',
                  style: TextStyle(fontSize: 12, color: context.lc.text),
                ),
              ),
            ],
          ),
        );
}

class _ErrorNotice extends StatelessWidget {
  final String text;
  final VoidCallback retry;
  const _ErrorNotice(this.text, this.retry);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: context.lc.danger, fontSize: 12),
          ),
        ),
        TextButton(onPressed: retry, child: const Text('Tải lại')),
      ],
    ),
  );
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final Widget? action;
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 48),
    child: LcEmptyState(
      framed: true,
      icon: icon,
      title: title,
      message: subtitle,
      actions: [?action],
    ),
  );
}

String _clock(DateTime value) {
  final local = value.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

String _day(DateTime value) {
  final local = value.toLocal();
  return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
}

String _dayLabel(DateTime value) {
  final local = value.toLocal();
  final now = DateTime.now();
  final diff = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(local.year, local.month, local.day)).inDays;
  final prefix = diff == 0
      ? 'Hôm nay, '
      : diff == 1
      ? 'Hôm qua, '
      : '';
  return '$prefix${_day(value)}';
}
