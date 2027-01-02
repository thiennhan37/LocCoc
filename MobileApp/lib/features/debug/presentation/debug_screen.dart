import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../users/data/user_api_client.dart';
import '../../notifications/data/push_notifications.dart';
import '../developer_tools.dart';
import '../jwt_inspection.dart';

class DebugScreen extends StatefulWidget {
  final UserApiClient api;
  final PushNotifications? push;
  final Future<void> Function() reloadProfile;
  final Future<void> Function() reloadCounts;
  const DebugScreen({
    super.key,
    required this.api,
    this.push,
    required this.reloadProfile,
    required this.reloadCounts,
  });
  @override
  State<DebugScreen> createState() => _DebugScreenState();
}

class _DebugScreenState extends State<DebugScreen> {
  bool busy = false;
  bool revealed = false;
  String? message;
  String? shownToken;
  Future<void> run(Future<void> Function() action) async {
    if (!developerToolsEnabled || busy || !widget.api.isCurrent) return;
    if (widget.api.session.accessToken.startsWith('demo-')) {
      setState(() => message = 'Phiên Demo không thực hiện thao tác máy chủ.');
      return;
    }
    setState(() {
      busy = true;
      revealed = false;
      message = null;
    });
    try {
      await action();
      if (mounted && widget.api.isCurrent) {
        setState(() => message = 'Đã hoàn tất thao tác.');
      }
    } catch (_) {
      if (mounted && widget.api.isCurrent) {
        setState(
          () => message =
              'Chưa hoàn tất thao tác. Hãy kiểm tra kết nối hoặc đăng nhập lại.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> copyAccessToken() async {
    if (!developerToolsEnabled || busy || !widget.api.isCurrent) return;
    final token = widget.api.session.accessToken;
    // Clipboard is updated only after an explicit development-only action.
    await run(() => Clipboard.setData(ClipboardData(text: token)));
  }

  Widget field(String label, String value, {bool mono = false}) {
    final t = context.lc;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: LcType.caption.copyWith(color: t.text2)),
          const SizedBox(height: 2),
          if (mono)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: t.surface2,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                value,
                style: LcType.caption.copyWith(
                  color: t.text,
                  fontFamily: 'monospace',
                  height: 1.5,
                ),
              ),
            )
          else
            SelectableText(
              value,
              style: LcType.bodyStrong.copyWith(color: t.text),
            ),
        ],
      ),
    );
  }

  Widget _card(List<Widget> children) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
    decoration: BoxDecoration(
      color: context.lc.surface,
      borderRadius: BorderRadius.circular(LcTokens.rCard),
      border: Border.all(color: context.lc.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!developerToolsEnabled) return const SizedBox.shrink();
    final t = context.lc;
    if (!widget.api.isCurrent) {
      return Center(
        child: Text(
          'Phiên client đã kết thúc.',
          style: LcType.body.copyWith(color: t.text2),
        ),
      );
    }
    final session = widget.api.session;
    if (shownToken != session.accessToken || !widget.api.isCurrent) {
      shownToken = session.accessToken;
      revealed = false;
    }
    final claims = inspectJwt(session.accessToken);
    return ListView(
      key: const Key('development_debug_panel'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Text('Gỡ lỗi', style: LcType.tabTitle.copyWith(color: t.text)),
        const SizedBox(height: 12),
        const LcNotice(
          tone: LcTone.warning,
          icon: PhosphorIconsRegular.wrench,
          title: 'Chỉ dùng khi phát triển',
          message:
              'Claims JWT chỉ để quan sát. Máy chủ quyết định quyền và trạng thái phiên.',
        ),
        _card([
          field('Tài khoản', '${session.user.email ?? ''}\n${session.user.id}'),
          field('API base URL', widget.api.auth.baseUrl),
          field(
            'TTL được server cấp',
            '${session.expiresIn} giây (không xác nhận phiên còn hiệu lực)',
          ),
          field(
            'Trạng thái client',
            widget.api.isCurrent
                ? 'Đang dùng phiên hiện tại'
                : 'Phiên client đã kết thúc',
          ),
          field(
            'Claims JWT (chưa xác minh)',
            claims == null
                ? 'Không có JWT phù hợp để đọc.'
                : const JsonEncoder.withIndent('  ').convert(claims),
            mono: true,
          ),
          field(
            'Access token',
            revealed && widget.api.isCurrent ? session.accessToken : '••••••••',
            mono: revealed,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: LcButton(
                  key: const Key('debug_reveal_access'),
                  label: revealed ? 'Che token' : 'Hiện token',
                  icon: revealed
                      ? PhosphorIconsRegular.eyeSlash
                      : PhosphorIconsRegular.eye,
                  kind: LcButtonKind.neutral,
                  height: 42,
                  onPressed: busy || !widget.api.isCurrent
                      ? null
                      : () => setState(() => revealed = !revealed),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LcButton(
                  key: const Key('debug_copy_access'),
                  label: 'Sao chép',
                  icon: PhosphorIconsRegular.copy,
                  kind: LcButtonKind.neutral,
                  height: 42,
                  onPressed: busy ? null : copyAccessToken,
                ),
              ),
            ],
          ),
        ]),
        if (widget.push != null)
          ValueListenableBuilder<PushDiagnostics>(
            valueListenable: widget.push!.diagnostics,
            builder: (_, status, _) => _card([
              field(
                'Firebase đã khởi tạo',
                status.firebaseInitialized ? 'Có' : 'Chưa',
              ),
              field(
                'Quyền thông báo',
                status.permission?.name ?? 'Chưa xác định',
              ),
              field('Đăng ký thiết bị với server', status.registration.name),
            ]),
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'Push: chưa khởi tạo client cho phiên này.',
              style: LcType.caption.copyWith(color: t.text2),
            ),
          ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(message!, style: LcType.body.copyWith(color: t.text)),
          ),
        if (busy)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(color: t.accent),
          ),
        const SizedBox(height: 16),
        LcButton(
          key: const Key('debug_force_refresh'),
          label: 'Force Refresh',
          icon: PhosphorIconsRegular.arrowsClockwise,
          onPressed: busy
              ? null
              : () => run(() async {
                  await widget.api.forceRefresh();
                }),
        ),
        const SizedBox(height: 10),
        LcButton(
          key: const Key('debug_reload_profile'),
          label: 'Tải lại hồ sơ',
          kind: LcButtonKind.neutral,
          onPressed: busy ? null : () => run(widget.reloadProfile),
        ),
        const SizedBox(height: 10),
        LcButton(
          key: const Key('debug_reload_counts'),
          label: 'Tải lại số bạn bè và thông báo',
          kind: LcButtonKind.neutral,
          onPressed: busy ? null : () => run(widget.reloadCounts),
        ),
      ],
    );
  }
}
