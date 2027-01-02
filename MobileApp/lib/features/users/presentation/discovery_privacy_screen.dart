import 'package:flutter/material.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../data/user_api_client.dart';

class DiscoveryPrivacyScreen extends StatefulWidget {
  final UserApiClient api;
  const DiscoveryPrivacyScreen({super.key, required this.api});
  @override
  State<DiscoveryPrivacyScreen> createState() => _DiscoveryPrivacyScreenState();
}

class _DiscoveryPrivacyScreenState extends State<DiscoveryPrivacyScreen> {
  Map<String, dynamic>? privacy;
  String? error;
  bool saving = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final value = await widget.api.request('GET', 'me/privacy');
      if (mounted) {
        setState(() {
          privacy = value;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = userError(e));
    }
  }

  Future<void> save(String field, bool value) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final result = await widget.api.request(
        'PATCH',
        'me/privacy',
        body: {field: value},
      );
      if (mounted) {
        setState(() {
          privacy = result;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = userError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _toggle(
    LcTokens t, {
    required Key key,
    required IconData icon,
    required String title,
    required String description,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) => Padding(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: t.accentSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: t.accent, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: LcType.bodyStrong.copyWith(color: t.text),
              ),
            ),
            Switch(key: key, value: value, onChanged: onChanged),
          ],
        ),
        const SizedBox(height: 8),
        Text(description, style: LcType.caption.copyWith(color: t.text2)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final p = privacy;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: const LcTopBar(title: 'Quyền riêng tư kết bạn'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (p == null && error == null)
            LinearProgressIndicator(color: t.accent),
          if (p != null) ...[
            Text(
              'Chọn cách bạn xuất hiện trong gợi ý và mục bạn chung.',
              style: LcType.body.copyWith(color: t.text2),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(LcTokens.rCard),
                border: Border.all(color: t.line),
              ),
              child: Column(
                children: [
                  _toggle(
                    t,
                    key: const Key('privacy_recommendable'),
                    icon: PhosphorIconsRegular.userPlus,
                    title: 'Xuất hiện trong gợi ý',
                    description:
                        'Khi tắt, mọi người vẫn tìm được bạn bằng tên hoặc username.',
                    value: p['recommendable'] == true,
                    onChanged: saving ? null : (v) => save('recommendable', v),
                  ),
                  Divider(height: 1, color: t.line),
                  _toggle(
                    t,
                    key: const Key('privacy_mutual'),
                    icon: PhosphorIconsRegular.usersThree,
                    title: 'Hiển thị bạn chung',
                    description:
                        'Khi tắt, mục bạn chung của bạn được ẩn và bạn không làm cầu nối cho gợi ý mới.',
                    value: p['mutualVisibility'] == true,
                    onChanged: saving
                        ? null
                        : (v) => save('mutualVisibility', v),
                  ),
                ],
              ),
            ),
            if (p['mutualVisibility'] != true) ...[
              const SizedBox(height: 14),
              const LcNotice(
                tone: LcTone.danger,
                icon: PhosphorIconsRegular.info,
                message:
                    'Dù tắt mục bạn chung, bạn vẫn xem được bạn chung mà người khác cho phép hiển thị.',
              ),
            ],
          ],
          if (saving)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: LinearProgressIndicator(color: t.accent),
            ),
          if (error != null) ...[
            const SizedBox(height: 12),
            LcNotice(
              tone: LcTone.danger,
              icon: PhosphorIconsFill.warningCircle,
              message: error!,
              actions: [
                TextButton(
                  onPressed: saving ? null : load,
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
