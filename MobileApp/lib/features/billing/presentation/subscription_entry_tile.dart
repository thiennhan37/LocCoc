import 'package:flutter/material.dart';

import '../../users/data/user_api_client.dart';
import '../data/billing_api_client.dart';
import '../domain/models/billing_models.dart';
import 'billing_formatters.dart';

class SubscriptionEntryTile extends StatefulWidget {
  final UserApiClient account;
  final VoidCallback onTap;

  const SubscriptionEntryTile({
    super.key,
    required this.account,
    required this.onTap,
  });

  @override
  State<SubscriptionEntryTile> createState() => _SubscriptionEntryTileState();
}

class _SubscriptionEntryTileState extends State<SubscriptionEntryTile> {
  late final BillingApiClient _billing =
      BillingApiClient.forUserApi(widget.account);
  UserSubscriptionModel? _subscription;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.account.coordinator == null ||
        !RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          caseSensitive: false,
        ).hasMatch(widget.account.session.user.id)) {
      _loading = false;
        _error = 'Chưa thể xác minh gói dịch vụ.';
      return;
    }
    _loadSubscription();
  }

  Future<void> _loadSubscription() async {
    try {
      final subscription = await _billing.getCurrentSubscription();
      if (!mounted) return;
      setState(() {
        _subscription = subscription;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = userError(error);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final subtitle = _loading
        ? 'Đang tải gói hiện tại...'
        : _error != null
        ? 'Chưa thể tải gói hiện tại.'
        : _subscription == null
        ? 'Gói miễn phí mặc định'
        : '${_subscription!.tier.name} đến ${formatBillingDate(_subscription!.expiresAt)}';
    return Card(
      child: ListTile(
        key: const Key('profile_subscription_plans'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: colors.primaryContainer,
          foregroundColor: colors.primary,
          child: const Icon(Icons.workspace_premium_outlined),
        ),
        title: const Text(
          'Gói dịch vụ & Nâng cấp',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!_loading && _error == null)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _subscription?.tier.code ?? 'FREE',
                  style: TextStyle(
                    color: colors.onPrimaryContainer,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
        onTap: widget.onTap,
      ),
    );
  }
}
