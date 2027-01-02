import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../auth/data/services/auth_api_client.dart';
import '../../users/data/user_api_client.dart';
import '../data/subscription_api.dart';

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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(plan.name),
        content: Text(
          'Thanh toán ${_money(plan.price)} cho ${plan.durationDays} ngày sử dụng qua PayOS.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Tiếp tục với PayOS'),
          ),
        ],
      ),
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
    return '$formatted ₫';
  }

  String _tier(String code) => switch (code) {
    'GOLD' => 'Gold',
    'VIP' => 'VIP',
    _ => code,
  };

  String _date(DateTime date) =>
      MaterialLocalizations.of(context).formatCompactDate(date.toLocal());

  Widget _orderCard(Checkout order) {
    final label = switch (order.status) {
      'SUCCESS' => 'Đã xác nhận thanh toán',
      'CANCELLED' => 'Đơn đã hủy',
      'EXPIRED' => 'Đơn đã hết hạn',
      'FAILED' => 'Thanh toán chưa hoàn tất',
      _ => 'Đang chờ thanh toán',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Gói ${_tier(order.tierCode)} · ${_money(order.amount)}'),
            Text('Mã đơn #${order.orderCode}'),
            if (order.isPending && order.url != null)
              TextButton.icon(
                onPressed: _busy ? null : () => _run(() => _openPayOS(order)),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Mở đơn PayOS'),
              ),
            if (order.isPending)
              TextButton(
                onPressed: _busy ? null : _load,
                child: const Text('Kiểm tra trạng thái'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _planCard(SubscriptionPlan plan) {
    final current = _active?.code == plan.code;
    final pending = _checkout?.isPending == true;
    final canRetry =
        pending && _checkout?.tierCode == plan.code && _checkout?.url == null;
    final canBuy =
        !_busy &&
        (!pending || canRetry) &&
        (_active?.code != 'VIP' || plan.code != 'GOLD');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Gói ${_tier(plan.code)}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text('${_money(plan.price)} / ${plan.durationDays} ngày'),
            if (plan.description?.isNotEmpty == true) ...[
              const SizedBox(height: 8),
              Text(plan.description!),
            ],
            const SizedBox(height: 12),
            FilledButton(
              key: ValueKey('subscription_plan_${plan.code}'),
              onPressed: canBuy ? () => _selectPlan(plan) : null,
              child: Text(
                canRetry
                    ? 'Thử mở lại đơn'
                    : current
                    ? 'Gia hạn'
                    : 'Chọn ${_tier(plan.code)}',
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = _active;
    final checkout = _checkout;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nâng cấp tài khoản'),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_plans != null)
              ListTile(
                leading: const Icon(Icons.workspace_premium_outlined),
                title: Text(
                  active == null
                      ? 'Gói hiện tại: Miễn phí'
                      : 'Gói hiện tại: ${_tier(active.code)}',
                ),
                subtitle: active == null
                    ? null
                    : Text('Có hiệu lực đến ${_date(active.endDate)}'),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (checkout != null) _orderCard(checkout),
            if (_plans?.isEmpty == true)
              const ListTile(title: Text('Hiện chưa có gói mở bán.')),
            for (final plan in _plans ?? const <SubscriptionPlan>[])
              _planCard(plan),
          ],
        ),
      ),
    );
  }
}
