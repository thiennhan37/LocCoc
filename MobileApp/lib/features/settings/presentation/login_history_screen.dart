import 'package:mobile_app/core/theme/lc_tokens.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../auth/data/services/auth_api_client.dart';
import '../data/login_history_api.dart';

class LoginHistoryScreen extends StatefulWidget {
  final LoginHistoryApi api;
  final Future<void> Function() onCurrentSessionRevoked;
  const LoginHistoryScreen({
    super.key,
    required this.api,
    required this.onCurrentSessionRevoked,
  });
  @override
  State<LoginHistoryScreen> createState() => _LoginHistoryScreenState();
}

class _LoginHistoryScreenState extends State<LoginHistoryScreen>
    with WidgetsBindingObserver {
  List<LoginHistoryEntry> entries = [];
  String? cursor, error;
  bool loading = true,
      hasMore = false,
      revoking = false,
      confirming = false,
      ending = false;
  int version = 0;
  final expanded = <String>{};
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    version++;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !revoking && !confirming) load();
  }

  Future<void> finishCurrentSession() async {
    if (ending) return;
    ending = true;
    try {
      await widget.onCurrentSessionRevoked();
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Phiên không còn hiệu lực. Vui lòng đăng nhập lại.',
        );
      }
    } finally {
      ending = false;
    }
  }

  Future<void> load({bool more = false}) async {
    if (revoking || confirming || ending || (more && (loading || !hasMore))) {
      return;
    }
    final ticket = ++version;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final page = await widget.api.list(more ? cursor : null);
      final rows = (page['items'] as List)
          .map(
            (row) => LoginHistoryEntry.fromJson(
              Map<String, dynamic>.from(row as Map),
            ),
          )
          .toList();
      final info = Map<String, dynamic>.from(page['pageInfo'] as Map);
      final next = info['nextCursor'] as String?;
      if (info['hasMore'] == true && (next == null || next.isEmpty)) {
        throw const FormatException('Missing cursor');
      }
      if (!mounted || ticket != version) return;
      setState(() {
        entries = more
            ? [
                ...entries,
                ...rows.where((r) => !entries.any((e) => e.id == r.id)),
              ]
            : rows;
        cursor = next;
        hasMore = info['hasMore'] == true;
      });
    } on AuthApiException catch (e) {
      if (!mounted || ticket != version) return;
      if (e is SessionExpiredException) {
        await finishCurrentSession();
      } else {
        setState(() => error = 'Chưa thể tải lịch sử đăng nhập. Hãy thử lại.');
      }
    } catch (_) {
      if (mounted && ticket == version) {
        setState(() => error = 'Chưa thể tải lịch sử đăng nhập. Hãy thử lại.');
      }
    } finally {
      if (mounted && ticket == version) setState(() => loading = false);
    }
  }

  Future<void> revoke(LoginHistoryEntry entry) async {
    if (revoking || confirming || loading) return;
    setState(() => confirming = true);
    final accepted = await showLcConfirmSheet(
      context,
      leading: LcBadgeTile(
        icon: entry.isCurrent
            ? PhosphorIconsRegular.deviceMobile
            : PhosphorIconsRegular.signOut,
      ),
      title: entry.isCurrent
          ? 'Đăng xuất trên thiết bị này?'
          : 'Đăng xuất phiên khác?',
      subtitle: entry.isCurrent
          ? null
          : '${entry.deviceName} · ${date(entry.lastUsedAt)}',
      message: entry.isCurrent
          ? 'Đây là phiên bạn đang dùng. Ứng dụng sẽ quay về màn hình đăng nhập ngay.'
          : 'Thiết bị đó sẽ cần đăng nhập lại. Máy này không bị ảnh hưởng.',
      confirmLabel: entry.isCurrent
          ? 'Đăng xuất máy này'
          : 'Đăng xuất phiên đó',
      confirmKey: const Key('confirm_session_logout'),
      danger: entry.isCurrent,
    );
    if (!mounted) return;
    setState(() => confirming = false);
    if (accepted != true) return;
    setState(() {
      revoking = true;
      error = null;
    });
    try {
      final result = await widget.api.revoke(entry.id);
      if (!mounted) return;
      if (result['isCurrent'] == true || entry.isCurrent) {
        await finishCurrentSession();
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã đăng xuất phiên được chọn.')),
      );
    } on AuthApiException catch (e) {
      if (!mounted) return;
      if (e is SessionExpiredException) {
        await finishCurrentSession();
      } else if (e.statusCode == 404) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Phiên không còn khả dụng. Lịch sử đã được làm mới.'),
          ),
        );
      } else {
        setState(
          () => error =
              'Chưa thể đăng xuất phiên. Hãy kiểm tra kết nối và thử lại.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Chưa thể đăng xuất phiên. Hãy kiểm tra kết nối và thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => revoking = false);
    }
    if (mounted && error == null) await load();
  }

  String date(DateTime value) {
    final d = value.toLocal();
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${pad(d.day)}/${pad(d.month)}/${d.year} · ${pad(d.hour)}:${pad(d.minute)}';
  }

  Widget line(String label, String value) {
    final t = context.lc;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(label, style: LcType.caption.copyWith(color: t.text2)),
          ),
          Flexible(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: LcType.caption.copyWith(
                color: t.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget card(LoginHistoryEntry entry) {
    final t = context.lc;
    final open = expanded.contains(entry.id);
    final (statusText, statusColor) = entry.isCurrent
        ? ('Máy này', t.accent)
        : switch (entry.status) {
            'ACTIVE' => (entry.statusLabel, t.success),
            'REVOKED' => (entry.statusLabel, t.text2),
            _ => (entry.statusLabel, t.warning),
          };
    return Container(
      key: ValueKey('history_${entry.id}'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(LcTokens.rCard),
        border: Border.all(
          color: entry.isCurrent ? t.accent : t.line,
          width: entry.isCurrent ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: t.accentSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  entry.platform == 'web'
                      ? PhosphorIconsRegular.desktop
                      : PhosphorIconsRegular.deviceMobile,
                  color: t.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.deviceName,
                      style: LcType.bodyStrong.copyWith(color: t.text),
                    ),
                    Text(
                      statusText,
                      style: LcType.caption.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (entry.isCurrent)
                const LcStatusPill(
                  label: 'Phiên hiện tại',
                  tone: LcTone.accent,
                ),
            ],
          ),
          const SizedBox(height: 8),
          line('Đăng nhập', date(entry.createdAt)),
          line('Dùng gần nhất', date(entry.lastUsedAt)),
          line('Hết hạn', date(entry.expiresAt)),
          if (entry.revokedAt != null)
            line('Đã đăng xuất', date(entry.revokedAt!)),
          if (open) ...[
            line('Địa chỉ IP', entry.ip ?? 'Không xác định'),
            if (entry.userAgent != null)
              line('Trình duyệt / ứng dụng', entry.userAgent!),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: LcButton(
                  label: open ? 'Thu gọn' : 'Chi tiết',
                  icon: open
                      ? PhosphorIconsBold.caretUp
                      : PhosphorIconsBold.caretDown,
                  kind: LcButtonKind.neutral,
                  height: 40,
                  onPressed: () => setState(
                    () => open
                        ? expanded.remove(entry.id)
                        : expanded.add(entry.id),
                  ),
                ),
              ),
              if (entry.status == 'ACTIVE') ...[
                const SizedBox(width: 10),
                Expanded(
                  child: LcButton(
                    key: ValueKey('revoke_${entry.id}'),
                    label: 'Đăng xuất',
                    icon: PhosphorIconsRegular.signOut,
                    kind: LcButtonKind.dangerSoft,
                    height: 40,
                    onPressed: revoking || confirming || loading
                        ? null
                        : () => revoke(entry),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: LcTopBar(
        title: 'Lịch sử đăng nhập',
        trailing: LcCircleButton(
          tooltip: 'Làm mới',
          icon: PhosphorIconsRegular.arrowClockwise,
          onPressed: loading || revoking || confirming ? null : () => load(),
        ),
      ),
      body: RefreshIndicator(
        color: t.accent,
        onRefresh: load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(
              'Các lần đăng nhập trong 90 ngày. Phiên còn hiệu lực không có '
              'nghĩa là thiết bị đang online.',
              style: LcType.caption.copyWith(color: t.text2),
            ),
            const SizedBox(height: 14),
            if (loading || revoking)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(color: t.accent),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: LcNotice(
                  tone: LcTone.danger,
                  icon: PhosphorIconsFill.warningCircle,
                  message: error!,
                  actions: [
                    TextButton(
                      onPressed: loading || revoking
                          ? null
                          : () => load(more: entries.isNotEmpty && hasMore),
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            if (!loading && error == null && entries.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: LcEmptyState(
                  icon: PhosphorIconsRegular.clockCounterClockwise,
                  title: 'Chưa có lịch sử đăng nhập.',
                  message: 'Các phiên đăng nhập sẽ xuất hiện ở đây.',
                ),
              ),
            ...entries.map(card),
            if (hasMore)
              LcButton(
                label: 'Xem thêm',
                kind: LcButtonKind.tonal,
                onPressed: loading || revoking ? null : () => load(more: true),
              ),
          ],
        ),
      ),
    );
  }
}
