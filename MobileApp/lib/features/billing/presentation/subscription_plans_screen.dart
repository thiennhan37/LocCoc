import 'package:flutter/material.dart';

import '../../users/data/user_api_client.dart';
import '../data/billing_api_client.dart';
import '../domain/models/billing_models.dart';
import 'billing_formatters.dart';
import 'payos_checkout_screen.dart';

class SubscriptionPlansScreen extends StatefulWidget {
  final UserApiClient account;
  final BillingApiClient billing;

  const SubscriptionPlansScreen({
    super.key,
    required this.account,
    required this.billing,
  });

  @override
  State<SubscriptionPlansScreen> createState() =>
      _SubscriptionPlansScreenState();
}

class _SubscriptionPlansScreenState extends State<SubscriptionPlansScreen> {
  UserSubscriptionModel? _subscription;
  List<UserSubscriptionModel> _subscriptionHistory = const [];
  List<TierModel> _tiers = const [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await Future.wait<Object?>([
        widget.billing.getCurrentSubscription(),
        widget.billing.getSubscriptionHistory(),
        widget.billing.getAvailableTiers(),
      ]);
      if (!mounted) return;
      setState(() {
        _subscription = values[0] as UserSubscriptionModel?;
        _subscriptionHistory = values[1] as List<UserSubscriptionModel>;
        _tiers = values[2] as List<TierModel>;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = userError(error);
      });
    }
  }

  Future<void> _checkout(TierModel tier) async {
    if (tier.price <= 0 ||
        _subscription?.tier.id == tier.id ||
        !widget.account.isCurrent) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PayOSCheckoutScreen(
          account: widget.account,
          billing: widget.billing,
          tier: tier,
          attempt: widget.billing.startCheckout(tier.id),
        ),
      ),
    );
    if (mounted && widget.account.isCurrent) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheduledSubscriptions =
        _subscriptionHistory
            .where(
              (subscription) =>
                  subscription.status == SubscriptionStatus.scheduled,
            )
            .toList()
          ..sort((a, b) => a.startDate.compareTo(b.startDate));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gói dịch vụ'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            if (_loading && _tiers.isEmpty)
              const _PlansLoadingState()
            else ...[
              if (_error != null) ...[
                _InlineMessage(
                  message: _error!,
                  icon: Icons.cloud_off_outlined,
                  isError: true,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Thử tải lại'),
                ),
                const SizedBox(height: 20),
              ],
              _CurrentPlanCard(
                subscription: _subscription,
                scheduledSubscriptions: scheduledSubscriptions,
                loading: _loading,
              ),
              const SizedBox(height: 28),
              Text(
                'Chọn gói phù hợp',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Thanh toán được xác nhận an toàn qua PayOS.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              if (_tiers.isEmpty && !_loading)
                const _InlineMessage(
                  message: 'Hiện chưa có gói dịch vụ nào để hiển thị.',
                  icon: Icons.inventory_2_outlined,
                )
              else
                for (final tier in _tiers)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _TierCard(
                      tier: tier,
                      isCurrent: _subscription?.tier.id == tier.id,
                      onChoose: () => _checkout(tier),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlansLoadingState extends StatelessWidget {
  const _PlansLoadingState();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 16),
      const LinearProgressIndicator(),
      const SizedBox(height: 20),
      for (var index = 0; index < 3; index++) ...[
        Card(
          key: ValueKey('plans_loading_$index'),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 130,
                  height: 18,
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  width: 100,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ],
  );
}

class _CurrentPlanCard extends StatelessWidget {
  final UserSubscriptionModel? subscription;
  final List<UserSubscriptionModel> scheduledSubscriptions;
  final bool loading;

  const _CurrentPlanCard({
    required this.subscription,
    required this.scheduledSubscriptions,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final current = subscription;
    final title = current?.tier.name ?? 'Gói miễn phí mặc định';
    final details = current == null
        ? 'Bạn đang dùng quyền lợi cơ bản.'
        : 'Có hiệu lực đến ${formatBillingDate(current.expiresAt)}';
    return Card(
      color: colors.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: colors.surface,
              foregroundColor: colors.primary,
              child: const Icon(Icons.workspace_premium_outlined),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Gói hiện tại',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    loading ? 'Đang kiểm tra...' : title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    loading ? 'Đang cập nhật trạng thái gói.' : details,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  if (current != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Trạng thái: ${_subscriptionStatusLabel(current.status)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ],
                  if (scheduledSubscriptions.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    for (
                      var index = 0;
                      index < scheduledSubscriptions.length;
                      index++
                    ) ...[
                      Text(
                        '${index == 0 ? 'Gói tiếp theo' : 'Sau đó'}: ${scheduledSubscriptions[index].tier.name}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Từ ${formatBillingDate(scheduledSubscriptions[index].startDate)} đến ${formatBillingDate(scheduledSubscriptions[index].endDate)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TierCard extends StatelessWidget {
  final TierModel tier;
  final bool isCurrent;
  final VoidCallback onChoose;

  const _TierCard({
    required this.tier,
    required this.isCurrent,
    required this.onChoose,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final canCheckout = tier.price > 0 && !isCurrent;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tier.name,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (tier.description?.isNotEmpty ?? false) ...[
                        const SizedBox(height: 4),
                        Text(
                          tier.description!,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
                if (isCurrent)
                  Chip(
                    label: const Text('Đang dùng'),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              tier.price <= 0 ? 'Miễn phí' : formatVnd(tier.price),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: colors.primary,
              ),
            ),
            Text(
              '${tier.durationDays} ngày',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
            if (tier.features.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Quyền lợi',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: tier.features
                    .map(
                      (feature) => Chip(
                        avatar: Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: colors.primary,
                        ),
                        label: Text(billingLabel(feature)),
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(growable: false),
              ),
            ],
            if (tier.limits.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Giới hạn sử dụng',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              for (final limit in tier.limits.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(child: Text(billingLabel(limit.key))),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          billingValue(limit.value, key: limit.key),
                          textAlign: TextAlign.end,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: Key('choose_tier_${tier.id}'),
                onPressed: canCheckout ? onChoose : null,
                child: Text(
                  isCurrent
                      ? 'Gói hiện tại'
                      : tier.price <= 0
                      ? 'Không cần thanh toán'
                      : 'Chọn gói',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineMessage extends StatelessWidget {
  final String message;
  final IconData icon;
  final bool isError;

  const _InlineMessage({
    required this.message,
    required this.icon,
    this.isError = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isError ? colors.errorContainer : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isError
              ? colors.error.withValues(alpha: 0.3)
              : colors.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: isError ? colors.error : colors.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}

String _subscriptionStatusLabel(SubscriptionStatus status) => switch (status) {
  SubscriptionStatus.active => 'Đang hoạt động',
  SubscriptionStatus.scheduled => 'Đã xếp lịch',
  SubscriptionStatus.expired => 'Đã hết hạn',
  SubscriptionStatus.cancelled => 'Đã hủy',
  SubscriptionStatus.replaced => 'Đã thay thế',
};
