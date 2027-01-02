import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../auth/data/services/auth_api_client.dart';
import '../../users/data/user_api_client.dart';
import '../data/billing_api_client.dart';
import '../domain/models/billing_models.dart';
import 'billing_formatters.dart';
import 'subscription_plans_screen.dart';

class PaymentResultScreen extends StatefulWidget {
  final UserApiClient account;
  final BillingApiClient billing;
  final int? orderCode;

  const PaymentResultScreen({
    super.key,
    required this.account,
    required this.billing,
    required this.orderCode,
  });

  @override
  State<PaymentResultScreen> createState() => _PaymentResultScreenState();
}

class _PaymentResultScreenState extends State<PaymentResultScreen> {
  PaymentTransactionModel? _payment;
  UserSubscriptionModel? _subscription;
  String? _paymentError;
  String? _subscriptionError;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _paymentError = null;
      _subscriptionError = null;
    });
    final orderCode = widget.orderCode;
    if (orderCode == null || orderCode <= 0) {
      _paymentError =
          'Không nhận được mã đơn hàng. Hãy mở lịch sử giao dịch để kiểm tra.';
    } else {
      try {
        _payment = await widget.billing.getPayment(
          orderCode,
          verifyProvider: true,
        );
      } catch (error) {
        _paymentError = error is AuthApiException && error.statusCode >= 500
            ? 'Chưa thể xác minh trạng thái với PayOS. Hãy thử lại sau và kiểm tra log Payment Service.'
            : userError(error);
      }
    }
    try {
      _subscription = await widget.billing.getCurrentSubscription();
    } catch (error) {
      _subscriptionError = userError(error);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _openPlans() async {
    await Navigator.of(context).pushAndRemoveUntil<void>(
      MaterialPageRoute(
        builder: (_) => SubscriptionPlansScreen(
          account: widget.account,
          billing: widget.billing,
        ),
      ),
      (route) => route.isFirst,
    );
  }

  void _goHome() {
    unawaited(
      Navigator.of(context).pushNamedAndRemoveUntil<void>('/', (_) => false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final payment = _payment;
    final status = payment?.status;
    final icon = switch (status) {
      PaymentStatus.success => Icons.check_circle_outline_rounded,
      PaymentStatus.failed => Icons.error_outline_rounded,
      PaymentStatus.cancelled => Icons.cancel_outlined,
      PaymentStatus.pending || null => Icons.hourglass_top_rounded,
    };
    final headline = _loading
        ? 'Đang xác minh thanh toán'
        : switch (status) {
            PaymentStatus.success => 'Thanh toán thành công',
            PaymentStatus.failed => 'Thanh toán thất bại',
            PaymentStatus.cancelled => 'Giao dịch đã hủy',
            PaymentStatus.pending => 'Đang chờ xác nhận',
            null => 'Chưa xác định kết quả',
          };
    final statusColor = switch (status) {
      PaymentStatus.success => AppColors.success,
      PaymentStatus.failed || PaymentStatus.cancelled => colors.error,
      PaymentStatus.pending || null => colors.onSurfaceVariant,
    };
    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Kết quả thanh toán'),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
          children: [
            if (_loading) const LinearProgressIndicator(),
            const SizedBox(height: 24),
            Icon(icon, size: 72, color: statusColor),
            const SizedBox(height: 16),
            Text(
              headline,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Trạng thái hiển thị được xác nhận từ máy chủ, không lấy từ đường dẫn quay lại.',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    if (widget.orderCode != null)
                      _ResultRow(
                        label: 'Mã đơn hàng',
                        value: widget.orderCode.toString(),
                      ),
                    if (payment != null) ...[
                      if (widget.orderCode != null) const Divider(height: 24),
                      _ResultRow(
                        label: 'Số tiền',
                        value: formatVnd(payment.amount),
                      ),
                      const Divider(height: 24),
                      _ResultRow(
                        label: 'Trạng thái',
                        value: _paymentStatusLabel(payment.status),
                      ),
                    ],
                    if (_subscription != null) ...[
                      const Divider(height: 24),
                      _ResultRow(
                        label: 'Gói đang có hiệu lực',
                        value: _subscription!.tier.name,
                      ),
                      const Divider(height: 24),
                      _ResultRow(
                        label: 'Hết hạn',
                        value: formatBillingDate(_subscription!.expiresAt),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (_paymentError != null)
              _ResultMessage(
                message: _paymentError!,
                icon: Icons.info_outline_rounded,
              ),
            if (_subscriptionError != null)
              _ResultMessage(
                message: 'Chưa làm mới được gói dịch vụ: $_subscriptionError',
                icon: Icons.sync_problem_outlined,
              ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _loading ? null : _openPlans,
              icon: const Icon(Icons.workspace_premium_outlined),
              label: const Text('Quay về gói cước'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _goHome, child: const Text('Trang chủ')),
            if (!_loading &&
                (_paymentError != null ||
                    _subscriptionError != null ||
                    status == PaymentStatus.pending))
              TextButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Thử kiểm tra lại'),
              ),
          ],
        ),
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  final String label;
  final String value;

  const _ResultRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Text(
          label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      const SizedBox(width: 12),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    ],
  );
}

class _ResultMessage extends StatelessWidget {
  final String message;
  final IconData icon;

  const _ResultMessage({required this.message, required this.icon});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.error),
        const SizedBox(width: 10),
        Expanded(child: Text(message)),
      ],
    ),
  );
}

String _paymentStatusLabel(PaymentStatus status) => switch (status) {
  PaymentStatus.pending => 'Đang chờ xác nhận',
  PaymentStatus.success => 'Thành công',
  PaymentStatus.failed => 'Thất bại',
  PaymentStatus.cancelled => 'Đã hủy',
};
