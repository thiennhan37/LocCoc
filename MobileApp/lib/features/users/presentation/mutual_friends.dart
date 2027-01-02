import '../../../core/widgets/user_avatar.dart';
import '../../../core/utils/paginated_rows.dart';
import '../../auth/data/services/auth_api_client.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../data/user_api_client.dart';
import 'username_profile_screen.dart';

class MutualFriendsSummary extends StatelessWidget {
  final UserApiClient api;
  final String targetId;
  final Map<String, dynamic> evidence;
  final String? peerName;
  const MutualFriendsSummary({
    super.key,
    required this.api,
    required this.targetId,
    required this.evidence,
    this.peerName,
  });
  @override
  Widget build(BuildContext context) {
    if (evidence['state'] != 'available' ||
        evidence['count'] is! int ||
        (evidence['count'] as int) <= 0) {
      return const SizedBox.shrink();
    }
    final t = context.lc;
    final samples = (evidence['data'] as List? ?? []).whereType<Map>().toList();
    final names = samples
        .map((e) => e['displayName'] ?? e['username'])
        .join(', ');
    return Material(
      color: t.surface2,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MutualFriendsScreen(
              api: api,
              targetId: targetId,
              peerName: peerName,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 10, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (samples.isNotEmpty)
                UserAvatar(
                  avatarUrl: samples.first['avatarUrl'] as String?,
                  displayName:
                      (samples.first['displayName'] ??
                              samples.first['username'])
                          as String?,
                  size: 20,
                )
              else
                Icon(PhosphorIconsRegular.users, size: 18, color: t.text2),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '${evidence['count']} bạn chung${names.isEmpty ? '' : ': $names'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: LcType.caption.copyWith(color: t.text),
                ),
              ),
              const SizedBox(width: 2),
              Icon(PhosphorIconsRegular.caretRight, size: 14, color: t.text3),
            ],
          ),
        ),
      ),
    );
  }
}

class MutualFriendsScreen extends StatefulWidget {
  final UserApiClient api;
  final String targetId;
  final String? peerName;
  const MutualFriendsScreen({
    super.key,
    required this.api,
    required this.targetId,
    this.peerName,
  });
  @override
  State<MutualFriendsScreen> createState() => _MutualFriendsScreenState();
}

class _MutualFriendsScreenState extends State<MutualFriendsScreen> {
  List<Map<String, dynamic>> rows = [];
  String? cursor;
  String? message;
  bool loading = false;
  bool hasMore = false;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool more = false}) async {
    if (loading) return;
    final version = ++generation;
    final epoch = widget.api.discoveryEpoch;
    setState(() {
      loading = true;
      message = null;
    });
    try {
      final data = await widget.api.list(
        'profiles/${widget.targetId}/mutual-friends',
        cursor: more ? cursor : null,
      );
      if (!mounted ||
          version != generation ||
          epoch != widget.api.discoveryEpoch) {
        return;
      }
      final items = (data['data'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      setState(() {
        final hidden =
            data['state'] == 'hidden' || data['state'] == 'unavailable';
        rows = hidden ? [] : mergeUniqueRows(more ? rows : [], items);
        cursor = hidden ? null : data['nextCursor'] as String?;
        hasMore = !hidden && data['hasMore'] == true;
        message = switch (data['state']) {
          'hidden' => 'Mục bạn chung hiện không được hiển thị.',
          'unavailable' => 'Thông tin bạn chung tạm chưa khả dụng.',
          _ =>
            data['partial'] == true
                ? 'Danh sách bạn chung đang được cập nhật. Hãy thử lại sau.'
                : null,
        };
      });
    } catch (e) {
      if (mounted && version == generation) {
        setState(() {
          if (e is AuthApiException && e.statusCode == 404) {
            rows = [];
            cursor = null;
            hasMore = false;
          }
          message = userError(e);
        });
      }
    } finally {
      if (mounted && version == generation) setState(() => loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> row) async {
    final revision = widget.api.socialRevision;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UsernameProfileScreen(
          username: row['username'] as String,
          api: widget.api,
        ),
      ),
    );
    if (mounted && revision != widget.api.socialRevision) load();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final empty = !loading && rows.isEmpty && message == null;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: const LcTopBar(title: 'Bạn chung'),
      body: RefreshIndicator(
        color: t.accent,
        onRefresh: () => load(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            if (loading)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: LinearProgressIndicator(color: t.accent),
              ),
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: LcNotice(
                  tone: LcTone.warning,
                  icon: PhosphorIconsRegular.info,
                  message: message!,
                  actions: [
                    TextButton(
                      onPressed: loading ? null : load,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            if (empty)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: LcEmptyState(
                  framed: true,
                  icon: PhosphorIconsRegular.users,
                  title: 'Chưa có bạn chung',
                  message: 'Hai bạn chưa có bạn chung nào được phép hiển thị.',
                ),
              ),
            if (rows.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  widget.peerName == null
                      ? '${rows.length}${hasMore ? '+' : ''} bạn chung'
                      : '${rows.length}${hasMore ? '+' : ''} người là bạn chung với ${widget.peerName}',
                  style: LcType.caption.copyWith(color: t.text2),
                ),
              ),
            ...rows.map(
              (row) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: t.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(LcTokens.rCard),
                    side: BorderSide(color: t.line),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    title: Text(
                      row['displayName'] as String? ??
                          row['username'] as String,
                      style: LcType.bodyStrong.copyWith(color: t.text),
                    ),
                    subtitle: Text(
                      '@${row['username']}',
                      style: LcType.caption.copyWith(color: t.text2),
                    ),
                    leading: UserAvatar(
                      avatarUrl: row['avatarUrl'] as String?,
                      displayName:
                          row['displayName'] as String? ??
                          row['username'] as String?,
                    ),
                    trailing: Icon(
                      PhosphorIconsRegular.caretRight,
                      size: 18,
                      color: t.text3,
                    ),
                    onTap: () => _open(row),
                  ),
                ),
              ),
            ),
            if (hasMore)
              LcButton(
                label: 'Xem thêm',
                kind: LcButtonKind.tonal,
                onPressed: loading ? null : () => load(more: true),
              ),
          ],
        ),
      ),
    );
  }
}
