import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../data/user_api_client.dart';
import 'profile_link_session.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';

class ProfileShareCard extends StatefulWidget {
  final UserApiClient api;
  final VoidCallback onSearch;
  final Map<String, dynamic>? profile;
  final bool showCard;
  const ProfileShareCard({
    super.key,
    required this.api,
    required this.onSearch,
    this.profile,
    this.showCard = true,
  });
  @override
  State<ProfileShareCard> createState() => _ProfileShareCardState();
}

class _ProfileShareCardState extends State<ProfileShareCard> {
  late final Future<Map<String, dynamic>> profile = widget.profile == null
      ? widget.api.me()
      : Future.value(widget.profile);
  bool copying = false;

  Future<void> _copy(String link) async {
    setState(() => copying = true);
    try {
      await Clipboard.setData(ClipboardData(text: link));
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Đã sao chép liên kết.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chưa thể sao chép liên kết. Vui lòng thử lại.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => copying = false);
    }
  }

  Future<void> _share(BuildContext buttonContext, String link) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: link,
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chưa thể chia sẻ. Bạn có thể sao chép liên kết.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final content = Padding(
      padding: EdgeInsets.all(widget.showCard ? 16 : 0),
      child: FutureBuilder<Map<String, dynamic>>(
        future: profile,
        builder: (context, snapshot) {
          final data = snapshot.data;
          final username = data?['username'];
          final search = LcButton(
            label: 'Tìm bạn bằng tên',
            icon: PhosphorIconsRegular.magnifyingGlass,
            kind: LcButtonKind.ghost,
            height: 44,
            onPressed: widget.onSearch,
          );
          if (username is! String ||
              !RegExp(r'^[a-z0-9_]{2,30}$').hasMatch(username)) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    snapshot.hasError
                        ? 'Chưa tải được liên kết cá nhân. Hãy mở lại mục gợi ý.'
                        : snapshot.connectionState == ConnectionState.done
                        ? 'Hãy hoàn tất username để chia sẻ hồ sơ.'
                        : 'Đang tải liên kết cá nhân…',
                    textAlign: TextAlign.center,
                    style: LcType.body.copyWith(color: t.text2),
                  ),
                ),
                search,
              ],
            );
          }
          final link = Uri.https(appLinkHost, '/$username').toString();
          final name = (data?['displayName'] as String?)?.trim();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Chia sẻ hồ sơ',
                textAlign: TextAlign.center,
                style: LcType.barTitle.copyWith(
                  color: t.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                decoration: BoxDecoration(
                  color: t.accent,
                  borderRadius: BorderRadius.circular(LcTokens.rCard),
                ),
                child: Column(
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final qrSize = constraints.maxWidth.isFinite
                            ? math.max(
                                0.0,
                                math.min(150.0, constraints.maxWidth - 24),
                              )
                            : 150.0;
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: QrImageView(
                            data: link,
                            size: qrSize,
                            padding: EdgeInsets.zero,
                            backgroundColor: Colors.white,
                            semanticsLabel: 'Mã QR liên kết cá nhân',
                          ),
                        );
                      },
                    ),
                    if (name != null && name.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        name,
                        textAlign: TextAlign.center,
                        style: LcType.bodyStrong.copyWith(color: t.onAccent),
                      ),
                    ],
                    const SizedBox(height: 2),
                    SelectableText(
                      link,
                      textAlign: TextAlign.center,
                      style: LcType.caption.copyWith(
                        color: t.onAccent.withValues(alpha: .85),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: LcButton(
                      label: 'Sao chép',
                      icon: PhosphorIconsRegular.copy,
                      kind: LcButtonKind.neutral,
                      loading: copying,
                      onPressed: () => _copy(link),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Builder(
                      builder: (buttonContext) => LcButton(
                        label: 'Chia sẻ',
                        icon: PhosphorIconsRegular.shareNetwork,
                        onPressed: () => _share(buttonContext, link),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              search,
            ],
          );
        },
      ),
    );
    return widget.showCard
        ? Container(
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(LcTokens.rCard),
              border: Border.all(color: t.line),
            ),
            child: content,
          )
        : content;
  }
}
