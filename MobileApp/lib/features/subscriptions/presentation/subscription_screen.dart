import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../auth/data/services/auth_api_client.dart';
import '../../users/data/user_api_client.dart';
import '../data/subscription_api.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';

class SubscriptionScreen extends StatefulWidget {
  final UserApiClient account;
  final Future<void> Function() onSessionExpired;

  const SubscriptionScreen({
    super.key,
    required this.account,
    required this.onSessionExpired,
  });

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen>
    with WidgetsBindingObserver {
  late final _api = SubscriptionApi(widget.account);
  List<SubscriptionPlan>? _plans;
  ActiveSubscription? _active;
  Checkout? _checkout;
  String? _error;
  bool _busy = false;
  bool _returningFromPayOS = false;

  bool get _isCurrent => mounted && widget.account.isCurrent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _returningFromPayOS) {
      _returningFromPayOS = false;
      unawaited(_load());
    }
  }

  Future<void> _load() => _run(() async {
    // Reconcile the latest checkout before fetching the resulting active tier.
    final checkout = await _api.current();
    final plans = await _api.plans();
    final active = await _api.active();
    if (!_isCurrent) return;
    setState(() {
      _plans = plans;
      _active = active;
      _checkout = checkout;
    });
  });

  Future<void> _run(Future<void> Function() action) async {
    if (!_isCurrent || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on SessionExpiredException {
      if (_isCurrent) await widget.onSessionExpired();
    } on SessionChangedException {
      // Account switched while the request was in flight.
    } on AuthApiException catch (error) {
      if (_isCurrent) {
        setState(
          () => _error = switch (error.statusCode) {
            409 => 'Bạn có đơn PayOS đang chờ hoặc đang sử dụng gói VIP.',
            503 when error.message == 'PayOS chưa được cấu hình.' =>
              'PayOS chưa được cấu hình trên máy chủ.',
            503 => 'Dịch vụ nâng cấp hiện chưa sẵn sàng. Vui lòng thử lại sau.',
            502 => 'Chưa xác nhận được kết nối PayOS. Hãy thử kiểm tra lại.',
            _ => 'Không thể tải thông tin nâng cấp. Vui lòng thử lại.',
          },
        );
      }
    } catch (_) {
      if (_isCurrent) {
        setState(
          () => _error = 'Không thể thực hiện thao tác. Vui lòng thử lại.',
        );
      }
    } finally {
      if (_isCurrent) setState(() => _busy = false);
    }
  }

  Future<void> _selectPlan(SubscriptionPlan plan) async {
    final now = DateTime.now();
    final active = _active;
    final start =
        active != null &&
            active.code == plan.code &&
            active.endDate.isAfter(now)
        ? active.endDate.toLocal()
        : now;
    final until = start.add(Duration(days: plan.durationDays));
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        final t = context.lc;
        Widget row(String label, String value, {bool total = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: (total ? LcType.bodyStrong : LcType.label).copyWith(
                    color: total ? t.text : t.text2,
                  ),
                ),
              ),
              Text(
                value,
                style: total
                    ? LcType.contentTitle.copyWith(color: t.accent)
                    : LcType.label.copyWith(
                        color: t.text,
                        fontWeight: FontWeight.w600,
                      ),
              ),
            ],
          ),
        );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: _tierTile(plan.code, 56)),
                const SizedBox(height: 12),
                Text(
                  'Thanh toán gói ${_tier(plan.code)}',
                  textAlign: TextAlign.center,
                  style: LcType.contentTitle.copyWith(color: t.text),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: t.surface2,
                    borderRadius: BorderRadius.circular(LcTokens.rControl),
                  ),
                  child: Column(
                    children: [
                      row('Thời hạn', '${plan.durationDays} ngày'),
                      row('Hiệu lực đến', _date(until)),
                      row('Cổng thanh toán', 'PayOS'),
                      Divider(color: t.line, height: 12),
                      row('Tổng cộng', _money(plan.price), total: true),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                LcButton(
                  label: 'Tiếp tục với PayOS',
                  icon: PhosphorIconsRegular.arrowSquareOut,
                  onPressed: () => Navigator.pop(context, true),
                ),
                const SizedBox(height: 10),
                LcButton(
                  label: 'Quay lại',
                  kind: LcButtonKind.neutral,
                  onPressed: () => Navigator.pop(context, false),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (confirmed != true || !_isCurrent) return;
    await _run(() async {
      final order = await _api.checkout(plan.id);
      if (!_isCurrent) return;
      setState(() => _checkout = order);
      if (order.isPending && order.url != null && order.amount == plan.price) {
        await _openPayOS(order);
      } else if (order.status == 'SUCCESS') {
        final active = await _api.active();
        if (_isCurrent) setState(() => _active = active);
      }
    });
  }

  Future<void> _openPayOS(Checkout order) async {
    if (!_isCurrent || !order.isPending || order.url == null) return;
    _returningFromPayOS = true;
    try {
      if (await launchUrl(order.url!, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // The checkout remains available for the user to open again.
    }
    _returningFromPayOS = false;
    if (_isCurrent) {
      setState(() => _error = 'Không thể mở trang PayOS trên thiết bị này.');
    }
  }

  String _money(int amount) {
    final formatted = amount.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (match) => '${match[1]}.',
    );
    return '$formattedđ';
  }

  String _tier(String code) => switch (code) {
    'GOLD' => 'Gold',
    'VIP' => 'VIP',
    _ => code,
  };

  String _date(DateTime date) {
    final d = date.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year}';
  }

  Widget _tierTile(String? code, double size) {
    final t = context.lc;
    final (bg, fg, icon) = switch (code) {
      'GOLD' => (
        const Color(0xFFF2B233),
        const Color(0xFF3A2500),
        PhosphorIconsFill.star,
      ),
      'VIP' => (t.ink, const Color(0xFFF2B233), PhosphorIconsFill.crown),
      _ => (t.surface2, t.text2, PhosphorIconsRegular.user),
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * .3),
      ),
      child: Icon(icon, color: fg, size: size * .5),
    );
  }

  List<String> _benefits(SubscriptionPlan plan) => (plan.description ?? '')
      .split(RegExp(r'\n|;|•'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  Widget _orderNotice(Checkout order) {
    final t = context.lc;
    final (tone, icon, title, note) = switch (order.status) {
      'SUCCESS' => (
        LcTone.success,
        PhosphorIconsBold.check,
        'Đã xác nhận thanh toán',
        '',
      ),
      'CANCELLED' => (
        LcTone.danger,
        PhosphorIconsBold.x,
        'Đơn đã hủy',
        ', chưa trừ tiền',
      ),
      'EXPIRED' => (
        LcTone.warning,
        PhosphorIconsFill.hourglassMedium,
        'Đơn đã hết hạn',
        ', chưa trừ tiền',
      ),
      _ => (
        LcTone.danger,
        PhosphorIconsBold.warning,
        'Thanh toán chưa hoàn tất',
        '',
      ),
    };
    final (bg, fg) = tone.colors(t);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(LcTokens.rCard),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: fg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: bg, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: LcType.bodyStrong.copyWith(color: fg)),
                Text(
                  'Gói ${_tier(order.tierCode)} · ${_money(order.amount)}$note',
                  style: LcType.caption.copyWith(color: t.text),
                ),
                Text(
                  'Mã đơn #${order.orderCode}',
                  style: LcType.caption.copyWith(color: t.text2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _step(
    LcTokens t, {
    required IconData icon,
    required String title,
    required String subtitle,
    required int state, // 0 done, 1 current, 2 upcoming
    bool last = false,
  }) {
    final (bg, fg) = switch (state) {
      0 => (t.success, t.onAccent),
      1 => (t.accent, t.onAccent),
      _ => (t.surface2, t.text3),
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: fg),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: t.line,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: LcType.label.copyWith(
                      color: state == 2 ? t.text2 : t.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: LcType.caption.copyWith(color: t.text2),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pendingCard(Checkout order) {
    final t = context.lc;
    final tier = _tier(order.tierCode);
    final plan = _plans?.where((p) => p.code == order.tierCode).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(LcTokens.rCard),
            border: Border.all(color: t.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Gói $tier',
                          style: LcType.label.copyWith(color: t.text2),
                        ),
                        Text(
                          _money(order.amount),
                          style: LcType.tabTitle.copyWith(color: t.text),
                        ),
                      ],
                    ),
                  ),
                  const LcStatusPill(
                    label: 'Chờ thanh toán',
                    tone: LcTone.warning,
                    icon: PhosphorIconsRegular.clock,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _step(
                t,
                icon: PhosphorIconsBold.check,
                title: 'Đã tạo đơn',
                subtitle: 'Mã đơn #${order.orderCode}',
                state: 0,
              ),
              _step(
                t,
                icon: PhosphorIconsRegular.arrowSquareOut,
                title: 'Thanh toán trên PayOS',
                subtitle: 'Hoàn tất trong trình duyệt rồi quay lại đây',
                state: 1,
              ),
              _step(
                t,
                icon: PhosphorIconsRegular.star,
                title: 'Kích hoạt $tier',
                subtitle: 'Tự động sau khi PayOS xác nhận',
                state: 2,
                last: true,
              ),
              const SizedBox(height: 14),
              if (order.url != null)
                LcButton(
                  label: 'Mở đơn PayOS',
                  icon: PhosphorIconsRegular.arrowSquareOut,
                  onPressed: _busy ? null : () => _run(() => _openPayOS(order)),
                )
              else if (plan != null)
                LcButton(
                  key: ValueKey('subscription_plan_${plan.code}'),
                  label: 'Thử mở lại đơn',
                  icon: PhosphorIconsRegular.arrowClockwise,
                  onPressed: _busy ? null : () => _selectPlan(plan),
                ),
              const SizedBox(height: 10),
              LcButton(
                label: 'Kiểm tra trạng thái',
                icon: PhosphorIconsRegular.arrowClockwise,
                kind: LcButtonKind.neutral,
                onPressed: _busy ? null : _load,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Bạn có thể chọn gói khác sau khi đơn này được hoàn tất hoặc hết hạn.',
          textAlign: TextAlign.center,
          style: LcType.caption.copyWith(color: t.text2),
        ),
      ],
    );
  }

  Widget _planCard(SubscriptionPlan plan) {
    final t = context.lc;
    final current = _active?.code == plan.code;
    final includedInVip = _active?.code == 'VIP' && plan.code == 'GOLD';
    final checkout = _checkout;
    final lastForTier = checkout != null && checkout.tierCode == plan.code;
    final dark = plan.code == 'VIP';
    // VIP is an ink card in light mode and a deep accent card in dark mode.
    final nightMode = Theme.of(context).brightness == Brightness.dark;
    final cardBg = !dark
        ? t.surface
        : nightMode
        ? t.accentSoft
        : t.ink;
    final fg = dark && !nightMode ? t.onInk : t.text;
    final fg2 = dark && !nightMode ? t.onInk.withValues(alpha: .7) : t.text2;
    final label = includedInVip
        ? 'Đã bao gồm trong gói VIP'
        : current
        ? 'Gia hạn thêm ${plan.durationDays} ngày'
        : lastForTier && checkout.status == 'CANCELLED'
        ? 'Thử lại với ${_tier(plan.code)}'
        : lastForTier && checkout.status == 'EXPIRED'
        ? 'Tạo đơn ${_tier(plan.code)} mới'
        : _active?.code == 'GOLD' && plan.code == 'VIP'
        ? 'Nâng lên VIP'
        : 'Chọn ${_tier(plan.code)}';
    final benefits = _benefits(plan);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(LcTokens.rCard),
        border: Border.all(
          color: current ? t.accent : (dark ? cardBg : t.line),
          width: current ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Gói ${_tier(plan.code)}',
                          style: LcType.label.copyWith(
                            color: fg,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (current)
                          const LcStatusPill(
                            label: 'Đang dùng',
                            tone: LcTone.success,
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: _money(plan.price),
                            style: LcType.tabTitle.copyWith(color: fg),
                          ),
                          TextSpan(
                            text: ' / ${plan.durationDays} ngày',
                            style: LcType.label.copyWith(color: fg2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _tierTile(plan.code, 48),
            ],
          ),
          if (benefits.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final b in benefits)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      PhosphorIconsFill.checkCircle,
                      size: 18,
                      color: dark ? const Color(0xFFF2B233) : t.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(b, style: LcType.label.copyWith(color: fg)),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 14),
          LcButton(
            key: ValueKey('subscription_plan_${plan.code}'),
            label: label,
            icon: includedInVip ? PhosphorIconsBold.check : null,
            kind: dark ? LcButtonKind.primary : LcButtonKind.tonal,
            height: 48,
            onPressed: _busy || includedInVip || checkout?.isPending == true
                ? null
                : () => _selectPlan(plan),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final active = _active;
    final checkout = _checkout;
    final plans = [...?_plans]
      ..sort((a, b) {
        int rank(SubscriptionPlan p) => p.code == active?.code ? 0 : 1;
        return rank(a).compareTo(rank(b));
      });
    final Widget content;
    if (_plans == null && _error != null) {
      content = LcEmptyState(
        framed: true,
        icon: PhosphorIconsRegular.wifiSlash,
        title: 'Chưa kết nối được PayOS',
        message: _error!,
        actions: [
          LcButton(
            label: 'Thử lại',
            icon: PhosphorIconsRegular.arrowClockwise,
            expand: false,
            onPressed: _busy ? null : _load,
          ),
        ],
      );
    } else if (_plans == null) {
      content = Padding(
        padding: const EdgeInsets.only(top: 80),
        child: Center(child: CircularProgressIndicator(color: t.accent)),
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _tierTile(active?.code, 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Gói hiện tại',
                      style: LcType.caption.copyWith(color: t.text2),
                    ),
                    Text(
                      active == null ? 'Miễn phí' : _tier(active.code),
                      style: LcType.bodyStrong.copyWith(color: t.text),
                    ),
                  ],
                ),
              ),
              if (active != null)
                LcStatusPill(
                  label: 'Đến ${_date(active.endDate)}',
                  tone: LcTone.success,
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_error != null) ...[
            LcNotice(
              tone: LcTone.danger,
              icon: PhosphorIconsFill.warningCircle,
              title: 'Thanh toán tạm thời chưa sẵn sàng',
              message: _error!,
            ),
            const SizedBox(height: 14),
          ],
          if (checkout != null && checkout.isPending)
            _pendingCard(checkout)
          else ...[
            if (checkout != null) ...[
              _orderNotice(checkout),
              const SizedBox(height: 14),
            ],
            if (plans.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: LcEmptyState(
                  framed: true,
                  icon: PhosphorIconsRegular.star,
                  title: 'Hiện chưa có gói mở bán',
                  message: 'Các gói nâng cấp sẽ xuất hiện ở đây khi sẵn sàng.',
                  actions: [
                    LcButton(
                      label: 'Tải lại',
                      icon: PhosphorIconsRegular.arrowClockwise,
                      kind: LcButtonKind.tonal,
                      expand: false,
                      onPressed: _busy ? null : _load,
                    ),
                  ],
                ),
              ),
            for (final plan in plans) _planCard(plan),
          ],
        ],
      );
    }
    return Scaffold(
      backgroundColor: t.bg,
      appBar: LcTopBar(
        title: 'Nâng cấp tài khoản',
        trailing: LcCircleButton(
          tooltip: 'Làm mới',
          icon: PhosphorIconsRegular.arrowClockwise,
          onPressed: _busy ? null : _load,
        ),
      ),
      body: RefreshIndicator(
        color: t.accent,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (_busy && _plans != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: LinearProgressIndicator(color: t.accent),
              ),
            content,
          ],
        ),
      ),
    );
  }
}
