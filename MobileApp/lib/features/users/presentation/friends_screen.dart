import '../../../core/widgets/user_avatar.dart';
import '../../../core/utils/paginated_rows.dart';
import '../../auth/data/services/auth_api_client.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/theme/lc_tokens.dart';
import 'discovery_privacy_screen.dart';
import 'username_profile_screen.dart';
import '../data/user_api_client.dart';
import 'profile_share_card.dart';
import 'mutual_friends.dart';

class FriendsScreen extends StatefulWidget {
  final Widget? header;
  final UserApiClient api;
  final int initialTab;
  final bool autofocus;
  final bool embedded;
  final bool active;
  final bool singleTab;
  const FriendsScreen({
    super.key,
    required this.api,
    this.header,
    this.initialTab = 0,
    this.autofocus = false,
    this.embedded = false,
    this.active = true,
    this.singleTab = false,
  }) : assert(initialTab >= 0 && initialTab < 6),
       assert(!singleTab || !embedded);
  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final input = TextEditingController();
  Timer? debounce;
  Timer? _preparingRetry;
  static const _retrySeconds = [2, 4, 8];
  int generation = 0;
  int viewGeneration = 0;
  int tab = 0;
  int page = 0;
  String? cursor;
  String? discoveryState;
  bool degraded = false;
  bool loading = false;
  bool hasMore = false;
  String? error;
  List<Map<String, dynamic>> rows = [];
  final Set<String> busy = {};
  bool hasLoaded = false;
  late int observedRevision = widget.api.socialRevision;
  final labels = ['Tìm bạn', 'Lời mời', 'Đã gửi', 'Bạn bè', 'Đã chặn', 'Gợi ý'];

  /// Display order of the tab pills (design 85): friends first.
  static const _tabOrder = [3, 1, 2, 5, 0, 4];
  String get term => input.text
      .trim()
      .replaceFirst(RegExp(r'^@'), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .toLowerCase();
  bool get _validTerm =>
      term.length >= 2 &&
      term.length <= 100 &&
      RegExp(r"^[\p{L}\p{N}_ .'-]+$", unicode: true).hasMatch(term);
  String get path => [
    'search',
    'friend-requests',
    'friend-requests',
    'friends',
    'blocks',
    'recommendations',
  ][tab];
  @override
  void initState() {
    super.initState();
    tab = widget.initialTab;
    if (tab != 0 && widget.active) load();
  }

  @override
  void didUpdateWidget(covariant FriendsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) _preparingRetry?.cancel();
    if (widget.active &&
        !oldWidget.active &&
        (!hasLoaded ||
            discoveryState == 'preparing' ||
            observedRevision != widget.api.socialRevision)) {
      if (tab != 0 || term.length >= 2) load();
    }
  }

  @override
  void dispose() {
    debounce?.cancel();
    _preparingRetry?.cancel();
    generation++;
    input.dispose();
    super.dispose();
  }

  void change(String value) {
    debounce?.cancel();
    generation++;
    viewGeneration++;
    final invalid = term.length >= 2 && !_validTerm;
    setState(() {
      rows = [];
      page = 0;
      cursor = null;
      discoveryState = null;
      degraded = false;
      hasMore = false;
      error = invalid
          ? 'Từ khóa chỉ gồm chữ, số, dấu cách, _, ., \', - (tối đa một dấu @ ở đầu).'
          : null;
      loading = false;
    });
    if (_validTerm) {
      debounce = Timer(const Duration(milliseconds: 350), () => load());
    }
  }

  void select(int value) {
    if (widget.singleTab && value != widget.initialTab) return;
    debounce?.cancel();
    _preparingRetry?.cancel();
    generation++;
    viewGeneration++;
    final invalid = value == 0 && term.length >= 2 && !_validTerm;
    setState(() {
      tab = value;
      rows = [];
      page = 0;
      cursor = null;
      discoveryState = null;
      degraded = false;
      hasMore = false;
      loading = false;
      error = invalid
          ? 'Từ khóa chỉ gồm chữ, số, dấu cách, _, ., \', - (tối đa một dấu @ ở đầu).'
          : null;
    });
    if (tab != 0 || _validTerm) load();
  }

  Future<void> _openPrivacySettings() async {
    final revision = widget.api.socialRevision;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DiscoveryPrivacyScreen(api: widget.api),
      ),
    );
    if (mounted && revision != widget.api.socialRevision && tab == 5) {
      await load();
    }
  }

  Future<void> load({bool more = false, int retry = 0}) async {
    if (loading || (tab == 0 && !_validTerm)) {
      return;
    }
    _preparingRetry?.cancel();
    final ticket = ++generation;
    final api = widget.api;
    final epoch = api.discoveryEpoch;
    final next = more ? page + 1 : 1;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = await api.list(
        path,
        q: tab == 0 ? term : null,
        cursor: more && (tab == 0 || tab == 5) ? cursor : null,
        page: next,
        direction: tab == 1
            ? 'incoming'
            : tab == 2
            ? 'outgoing'
            : null,
      );
      if (!mounted ||
          ticket != generation ||
          api != widget.api ||
          epoch != api.discoveryEpoch) {
        return;
      }
      final items = (data['data'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      setState(() {
        rows = mergeUniqueRows(more ? rows : [], items);
        page = next;
        hasMore = data['hasMore'] == true;
        cursor = data['nextCursor'] as String?;
        discoveryState = data['state'] as String?;
        degraded = data['degraded'] == true;
        hasLoaded = true;
        observedRevision = widget.api.socialRevision;
      });
      if (widget.active &&
          tab == 5 &&
          !more &&
          rows.isEmpty &&
          discoveryState == 'preparing' &&
          retry < _retrySeconds.length) {
        _preparingRetry = Timer(Duration(seconds: _retrySeconds[retry]), () {
          if (mounted &&
              widget.active &&
              ticket == generation &&
              api == widget.api &&
              epoch == api.discoveryEpoch &&
              ModalRoute.of(context)?.isCurrent != false) {
            unawaited(load(retry: retry + 1));
          }
        });
      }
    } catch (e) {
      if (mounted && ticket == generation) setState(() => error = userError(e));
    } finally {
      if (mounted && ticket == generation) setState(() => loading = false);
    }
  }

  String peerId(Map<String, dynamic> row) => row['peer'] is Map
      ? (row['peer'] as Map)['id'] as String
      : row['id'] as String;

  Future<void> refreshPeer(String id, String username) async {
    final view = viewGeneration;
    final epoch = widget.api.discoveryEpoch;
    try {
      final profile = await widget.api.request(
        'GET',
        'profiles/by-username/${Uri.encodeComponent(username)}',
      );
      if (!mounted ||
          view != viewGeneration ||
          epoch != widget.api.discoveryEpoch) {
        return;
      }
      setState(() {
        final remove =
            (tab == 5 && profile['relationshipStatus'] != 'NONE') ||
            (tab == 3 && profile['relationshipStatus'] != 'FRIENDS') ||
            (tab == 1 && profile['relationshipStatus'] != 'INCOMING_PENDING') ||
            (tab == 2 && profile['relationshipStatus'] != 'OUTGOING_PENDING');
        if (remove) {
          rows.removeWhere((row) => peerId(row) == id);
        } else {
          rows = rows
              .map(
                (row) => peerId(row) == id
                    ? (row['peer'] is Map ? {...row, 'peer': profile} : profile)
                    : row,
              )
              .toList();
        }
        observedRevision = widget.api.socialRevision;
      });
    } catch (e) {
      if (!mounted || view != viewGeneration) return;
      if (e is AuthApiException && e.statusCode == 404) {
        setState(() => rows.removeWhere((row) => peerId(row) == id));
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userError(e))));
      }
    }
  }

  Future<void> openProfile(Map<String, dynamic> peer) async {
    final revision = widget.api.socialRevision;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UsernameProfileScreen(
          username: peer['username'] as String,
          api: widget.api,
        ),
      ),
    );
    if (mounted && revision != widget.api.socialRevision) {
      await refreshPeer(peer['id'] as String, peer['username'] as String);
    }
  }

  Future<void> action(
    String key,
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (busy.contains(key)) return;
    final contextGeneration = viewGeneration;
    generation++;
    setState(() {
      busy.add(key);
      loading = false;
    });
    bool reload = false;
    try {
      final result = await widget.api.request(method, path, body: body);
      if (!mounted || contextGeneration != viewGeneration) return;
      if (tab == 5 || tab == 0) {
        setState(() {
          final remove =
              path.startsWith('blocks/') ||
              (tab == 5 &&
                  (path.endsWith('/dismiss') || path == 'friend-requests'));
          if (remove) {
            rows.removeWhere((row) => row['id'] == key);
          } else {
            String? relationship;
            String? requestId;
            if (path == 'friend-requests') {
              relationship = 'OUTGOING_PENDING';
              requestId = result['id'] as String?;
            } else if (path.endsWith('/accept')) {
              relationship = 'FRIENDS';
            } else if (path.endsWith('/cancel') ||
                path.endsWith('/reject') ||
                path.startsWith('friends/')) {
              relationship = 'NONE';
            }
            if (relationship != null) {
              rows = rows
                  .map(
                    (row) => row['id'] == key
                        ? {
                            ...row,
                            'relationshipStatus': relationship,
                            'friendRequestId': requestId,
                          }
                        : row,
                  )
                  .toList();
            }
          }
          observedRevision = widget.api.socialRevision;
        });
        reload = rows.isEmpty;
      } else {
        setState(() {
          rows.removeWhere((row) => peerId(row) == key);
          observedRevision = widget.api.socialRevision;
        });
      }
    } catch (e) {
      if (!mounted || contextGeneration != viewGeneration) return;
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userError(e))));
      }
      // A conflict needs authoritative state, but successful local updates keep
      // already loaded pages and their cursor intact.
      final current = rows.where((row) => peerId(row) == key).firstOrNull;
      if (current != null) {
        final peer = current['peer'] is Map ? current['peer'] as Map : current;
        await refreshPeer(key, peer['username'] as String);
      }
    } finally {
      if (mounted) {
        setState(() => busy.remove(key));
        if (reload && contextGeneration == viewGeneration) {
          await load(more: tab == 5 && rows.isEmpty && hasMore);
        }
      }
    }
  }

  String _name(Map<String, dynamic> peer) =>
      peer['displayName'] as String? ?? peer['username'] as String? ?? '';

  Widget _peerAvatar(Map<String, dynamic> peer, double size) => UserAvatar(
    avatarUrl: peer['avatarUrl'] as String?,
    displayName: _name(peer),
    size: size,
  );

  Future<bool> _confirmBlock(Map<String, dynamic> peer) => showLcConfirmSheet(
    context,
    leading: LcBadgedAvatar(
      avatar: _peerAvatar(peer, 64),
      icon: PhosphorIconsBold.prohibit,
      danger: true,
    ),
    title: 'Chặn ${_name(peer)}?',
    subtitle: '@${peer['username'] ?? ''}',
    message: '',
    points: const [
      (PhosphorIconsRegular.userMinus, 'Quan hệ bạn bè sẽ bị hủy'),
      (PhosphorIconsRegular.envelopeSimple, 'Lời mời đang chờ sẽ bị hủy'),
    ],
    confirmLabel: 'Chặn ${_name(peer)}',
    confirmKey: const Key('confirm_social_action'),
    cancelLabel: 'Quay lại',
    danger: true,
  );

  Future<bool> _confirmUnfriend(Map<String, dynamic> peer) =>
      showLcConfirmSheet(
        context,
        leading: LcBadgedAvatar(
          avatar: _peerAvatar(peer, 64),
          icon: PhosphorIconsBold.userMinus,
        ),
        title: 'Hủy kết bạn với ${_name(peer)}?',
        subtitle: '@${peer['username'] ?? ''}',
        message: 'Bạn có thể gửi lời mời mới sau này.',
        confirmLabel: 'Hủy kết bạn',
        confirmKey: const Key('confirm_social_action'),
        cancelLabel: 'Quay lại',
      );

  Future<bool> _confirmUnblock(Map<String, dynamic> peer) => showLcConfirmSheet(
    context,
    leading: LcBadgedAvatar(
      avatar: _peerAvatar(peer, 64),
      icon: PhosphorIconsBold.lockSimpleOpen,
    ),
    title: 'Bỏ chặn ${_name(peer)}?',
    subtitle: '@${peer['username'] ?? ''}',
    message: 'Người này sẽ tìm thấy hồ sơ và gửi được lời mời kết bạn cho bạn.',
    confirmLabel: 'Bỏ chặn',
    confirmKey: const Key('confirm_social_action'),
    cancelLabel: 'Quay lại',
  );

  Future<void> _shareQr() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: ProfileShareCard(
        api: widget.api,
        showCard: false,
        onSearch: () {
          Navigator.pop(sheetContext);
          _openSearch();
        },
      ),
    ),
  );

  Future<void> _openSearch() async {
    if (!widget.embedded) {
      select(0);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            FriendsScreen(api: widget.api, autofocus: true, singleTab: true),
      ),
    );
    if (mounted && observedRevision != widget.api.socialRevision) {
      await load();
    }
  }

  Widget row(Map<String, dynamic> item) {
    final t = context.lc;
    final peer = item['peer'] is Map
        ? Map<String, dynamic>.from(item['peer'] as Map)
        : item;
    final id = peer['id'] as String;
    final relationship = tab == 1
        ? 'INCOMING_PENDING'
        : tab == 2
        ? 'OUTGOING_PENDING'
        : tab == 3
        ? 'FRIENDS'
        : peer['relationshipStatus'] ?? 'NONE';
    final requestId = item['peer'] is Map
        ? item['id']
        : peer['friendRequestId'];
    final disabled = busy.contains(id);
    void run(String method, String path, {Map<String, dynamic>? body}) =>
        action(id, method, path, body: body);
    Widget small(
      String label,
      VoidCallback onTap, {
      LcButtonKind kind = LcButtonKind.neutral,
    }) => LcButton(
      label: label,
      kind: kind,
      expand: false,
      height: 36,
      onPressed: disabled ? null : onTap,
    );
    Widget wide(
      String label,
      VoidCallback onTap, {
      LcButtonKind kind = LcButtonKind.neutral,
    }) => Expanded(
      child: LcButton(
        label: label,
        kind: kind,
        height: 42,
        onPressed: disabled ? null : onTap,
      ),
    );

    final menu = tab == 4
        ? null
        : PopupMenuButton<String>(
            enabled: !disabled,
            tooltip: 'Tùy chọn',
            icon: Icon(PhosphorIconsBold.dotsThree, color: t.text2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(LcTokens.rControl),
            ),
            onSelected: (v) async {
              if (v == 'profile') {
                await openProfile(peer);
                return;
              }
              final accepted = v == 'block'
                  ? await _confirmBlock(peer)
                  : await _confirmUnfriend(peer);
              if (accepted && mounted) {
                await action(
                  id,
                  v == 'block' ? 'PUT' : 'DELETE',
                  '${v == 'block' ? 'blocks' : 'friends'}/$id',
                );
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'profile',
                child: _menuItem(t, PhosphorIconsRegular.user, 'Xem hồ sơ'),
              ),
              if (relationship == 'FRIENDS')
                PopupMenuItem(
                  value: 'unfriend',
                  child: _menuItem(
                    t,
                    PhosphorIconsRegular.userMinus,
                    'Hủy kết bạn',
                  ),
                ),
              PopupMenuItem(
                value: 'block',
                child: _menuItem(
                  t,
                  PhosphorIconsRegular.prohibit,
                  'Chặn',
                  danger: true,
                ),
              ),
            ],
          );

    String? status;
    Color? statusColor;
    if (tab != 3 && tab != 4) {
      if (relationship == 'FRIENDS') {
        status = 'Bạn bè';
        statusColor = t.success;
      } else if (relationship == 'OUTGOING_PENDING') {
        status = 'Đã gửi lời mời';
        statusColor = t.accent;
      }
    }

    Widget? trailing;
    final below = <Widget>[];
    if (tab == 4) {
      trailing = small('Bỏ chặn', () async {
        if (await _confirmUnblock(peer) && mounted) {
          await action(id, 'DELETE', 'blocks/$id');
        }
      });
    } else if (relationship == 'OUTGOING_PENDING') {
      trailing = small(
        'Thu hồi',
        () => run('POST', 'friend-requests/$requestId/cancel'),
      );
    } else if (relationship == 'INCOMING_PENDING') {
      below.addAll([
        wide(
          'Chấp nhận',
          () => run('POST', 'friend-requests/$requestId/accept'),
          kind: LcButtonKind.primary,
        ),
        const SizedBox(width: 10),
        wide('Từ chối', () => run('POST', 'friend-requests/$requestId/reject')),
      ]);
    } else if (relationship == 'NONE') {
      if (tab == 5) {
        below.add(
          wide(
            'Kết bạn',
            () => run('POST', 'friend-requests', body: {'receiverId': id}),
            kind: LcButtonKind.primary,
          ),
        );
      } else {
        trailing = small(
          'Kết bạn',
          () => run('POST', 'friend-requests', body: {'receiverId': id}),
          kind: LcButtonKind.tonal,
        );
      }
    }
    if (tab == 5) {
      if (below.isNotEmpty) below.add(const SizedBox(width: 10));
      below.add(
        wide('Ẩn gợi ý', () => run('POST', 'recommendations/$id/dismiss')),
      );
    }

    return Container(
      key: ValueKey('social_card_$id'),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(LcTokens.rCard),
        border: Border.all(color: t.line),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: tab == 4 ? null : () => openProfile(peer),
          borderRadius: BorderRadius.circular(LcTokens.rCard),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _peerAvatar(peer, 48),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _name(peer),
                            style: LcType.bodyStrong.copyWith(color: t.text),
                          ),
                          Text(
                            '@${peer['username'] ?? ''}',
                            style: LcType.caption.copyWith(color: t.text2),
                          ),
                          if (status != null)
                            Text(
                              status,
                              style: LcType.caption.copyWith(
                                color: statusColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          if (peer['mutual'] is Map)
                            MutualFriendsSummary(
                              api: widget.api,
                              targetId: id,
                              evidence: Map<String, dynamic>.from(
                                peer['mutual'] as Map,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 8),
                      trailing,
                    ],
                    if (menu != null) menu else const SizedBox(width: 8),
                  ],
                ),
                if (below.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Row(children: below),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _menuItem(
    LcTokens t,
    IconData icon,
    String label, {
    bool danger = false,
  }) => Row(
    children: [
      Icon(icon, size: 20, color: danger ? t.danger : t.text),
      const SizedBox(width: 12),
      Text(
        label,
        style: LcType.label.copyWith(color: danger ? t.danger : t.text),
      ),
    ],
  );

  Widget _tabFilters(BuildContext context) {
    final t = context.lc;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final i in _tabOrder)
            if (!(widget.embedded && (i == 0 || i == 4)))
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(labels[i]),
                  selected: tab == i,
                  showCheckmark: false,
                  onSelected: (_) => select(i),
                  selectedColor: t.ink,
                  backgroundColor: t.surface,
                  side: BorderSide(color: tab == i ? t.ink : t.line),
                  shape: const StadiumBorder(),
                  labelStyle: LcType.label.copyWith(
                    color: tab == i ? t.onInk : t.text,
                    fontWeight: FontWeight.w600,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    final share = LcButton(
      label: 'Chia sẻ mã QR của tôi',
      icon: PhosphorIconsRegular.qrCode,
      kind: tab == 3 ? LcButtonKind.neutral : LcButtonKind.tonal,
      expand: false,
      onPressed: _shareQr,
    );
    final find = LcButton(
      label: 'Tìm bạn',
      icon: PhosphorIconsRegular.magnifyingGlass,
      expand: false,
      onPressed: _openSearch,
    );
    final (icon, title, message, actions) = switch (tab) {
      0 when term.isEmpty => (
        PhosphorIconsRegular.userFocus,
        'Tìm người bạn muốn kết nối',
        'Nhập ít nhất 2 ký tự. Tên có dấu, không dấu hay @username đều được.',
        <Widget>[share],
      ),
      0 => (
        PhosphorIconsRegular.userFocus,
        'Không có ai tên như vậy',
        'Kiểm tra lại chính tả hoặc mời bạn bè bằng mã QR của bạn.',
        <Widget>[share],
      ),
      1 => (
        PhosphorIconsRegular.envelopeSimple,
        'Chưa có lời mời nào',
        'Lời mời kết bạn mới sẽ hiện ở đây.',
        <Widget>[],
      ),
      2 => (
        PhosphorIconsRegular.paperPlaneTilt,
        'Chưa gửi lời mời nào',
        'Tìm bạn bè rồi gửi lời mời để kết nối.',
        <Widget>[find],
      ),
      3 => (
        PhosphorIconsRegular.users,
        'Thêm những người thân nhất',
        'Bạn bè sẽ thấy khoảnh khắc của bạn ngay khi bạn đăng.',
        <Widget>[find, share],
      ),
      4 => (
        PhosphorIconsRegular.shieldCheck,
        'Bạn chưa chặn ai',
        'Người bị chặn không thể tìm thấy hồ sơ hoặc gửi lời mời cho bạn.',
        <Widget>[],
      ),
      _ => (
        PhosphorIconsRegular.userPlus,
        switch (discoveryState) {
          'maintenance' => 'Hệ thống gợi ý đang tạm bảo trì.',
          'preparing' => 'Đang chuẩn bị gợi ý cho bạn.',
          'cold_start' => 'Tìm và kết nối người bạn đầu tiên để nhận gợi ý.',
          _ => 'Chưa có gợi ý phù hợp.',
        },
        'Kết bạn với vài người trước, gợi ý từ bạn chung sẽ hiện ở đây.',
        <Widget>[
          if (discoveryState == 'preparing' || discoveryState == 'maintenance')
            LcButton(
              label: 'Thử lại',
              icon: PhosphorIconsRegular.arrowClockwise,
              kind: LcButtonKind.tonal,
              expand: false,
              onPressed: loading ? null : () => load(),
            )
          else if (discoveryState != 'cold_start')
            find,
        ],
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 32),
      child: LcEmptyState(
        framed: true,
        icon: icon,
        title: title,
        message: message,
        actions: actions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final filters = widget.singleTab
        ? null
        : Padding(
            padding: EdgeInsets.fromLTRB(16, 4, widget.embedded ? 16 : 8, 8),
            child: Row(
              children: [
                Expanded(child: _tabFilters(context)),
                if (!widget.embedded)
                  LcCircleButton(
                    key: const Key('friends_privacy_button'),
                    tooltip: 'Quyền riêng tư kết bạn',
                    icon: PhosphorIconsRegular.slidersHorizontal,
                    size: 40,
                    onPressed: _openPrivacySettings,
                  ),
              ],
            ),
          );
    final search = tab != 0
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              key: const Key('friend-search'),
              controller: input,
              autofocus: widget.autofocus,
              onChanged: change,
              autocorrect: false,
              style: LcType.body.copyWith(color: t.text),
              decoration: InputDecoration(
                hintText: 'Tên hoặc @username',
                prefixIcon: const Icon(PhosphorIconsRegular.magnifyingGlass),
                suffixIcon: input.text.isEmpty
                    ? null
                    : IconButton(
                        key: const Key('clear_friend_search'),
                        tooltip: 'Xóa tìm kiếm',
                        onPressed: () {
                          input.clear();
                          change('');
                        },
                        icon: const Icon(PhosphorIconsFill.xCircle),
                      ),
              ),
            ),
          );
    final list = RefreshIndicator(
      color: t.accent,
      onRefresh: () async {
        debounce?.cancel();
        setState(() => loading = false);
        await load();
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (widget.embedded && widget.header != null)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(child: widget.header!),
            ),
          if (widget.embedded && filters != null)
            SliverPersistentHeader(
              pinned: true,
              delegate: _PinnedFilters(
                height: MediaQuery.textScalerOf(context).scale(14) * 1.5 + 36,
                background: t.bg,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: _tabFilters(context),
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            sliver: SliverList.list(
              children: [
                if (degraded && tab == 0)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: LcNotice(
                      tone: LcTone.warning,
                      icon: PhosphorIconsRegular.info,
                      message:
                          'Đang tìm theo tên và username. Thông tin bạn chung tạm chưa khả dụng.',
                    ),
                  ),
                if (loading)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: LinearProgressIndicator(color: t.accent),
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: LcNotice(
                      tone: LcTone.danger,
                      icon: PhosphorIconsFill.warningCircle,
                      message: error!,
                      actions: [
                        if (tab != 0 || _validTerm)
                          TextButton(
                            onPressed: () => load(),
                            child: const Text('Thử lại'),
                          ),
                      ],
                    ),
                  ),
                if (tab == 4 && rows.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Những người này không thể tìm thấy hồ sơ hoặc gửi lời mời cho bạn.',
                      style: LcType.caption.copyWith(color: t.text2),
                    ),
                  ),
                if (tab == 0 && rows.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${rows.length}${hasMore ? '+' : ''} kết quả',
                      style: LcType.caption.copyWith(color: t.text2),
                    ),
                  ),
                if (!loading && rows.isEmpty && error == null) _emptyState(),
                if (tab == 5 && discoveryState == 'cold_start')
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: ProfileShareCard(
                      api: widget.api,
                      onSearch: _openSearch,
                    ),
                  ),
                ...rows.map(row),
                if (hasMore)
                  LcButton(
                    label: 'Xem thêm',
                    kind: LcButtonKind.tonal,
                    onPressed: loading ? null : () => load(more: true),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: t.bg,
      appBar: widget.embedded
          ? null
          : LcTopBar(
              title: tab == 0
                  ? 'Tìm tài khoản'
                  : tab == 4
                  ? 'Đã chặn'
                  : 'Bạn bè',
            ),
      body: Column(
        children: [
          if (!widget.embedded && filters != null) filters,
          ?search,
          Expanded(child: list),
        ],
      ),
    );
  }
}

class _PinnedFilters extends SliverPersistentHeaderDelegate {
  _PinnedFilters({
    required this.height,
    required this.background,
    required this.child,
  });
  final double height;
  final Color background;
  final Widget child;

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      ColoredBox(
        color: background,
        child: Align(alignment: Alignment.centerLeft, child: child),
      );

  @override
  bool shouldRebuild(_PinnedFilters old) =>
      old.height != height ||
      old.background != background ||
      old.child != child;
}
