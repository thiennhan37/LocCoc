import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../users/data/user_api_client.dart';
import '../data/billing_api_client.dart';
import '../data/payment_link_session.dart';
import '../domain/models/billing_models.dart';
import 'billing_formatters.dart';
import 'payment_result_screen.dart';

class PayOSCheckoutScreen extends StatefulWidget {
  final UserApiClient account;
  final BillingApiClient billing;
  final TierModel tier;
  final CheckoutAttempt attempt;

  const PayOSCheckoutScreen({
    super.key,
    required this.account,
    required this.billing,
    required this.tier,
    required this.attempt,
  });

  @override
  State<PayOSCheckoutScreen> createState() => _PayOSCheckoutScreenState();
}

class _PayOSCheckoutScreenState extends State<PayOSCheckoutScreen> {
  CheckoutResponseModel? _checkout;
  Timer? _pollTimer;
  String? _error;
  bool _creating = true;
  bool _checking = false;
  bool _opening = false;
  bool _resultOpening = false;
  bool _externalResultReceived = false;
  PaymentLinkSession? _paymentLinks;
  String? _lastPaymentLink;

  @override
  void initState() {
    super.initState();
    unawaited(_createCheckout());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextSession = PaymentLinkScope.maybeOf(context);
    if (identical(nextSession, _paymentLinks)) return;
    _paymentLinks?.removeListener(_onPaymentLink);
    _paymentLinks = nextSession;
    _lastPaymentLink = nextSession?.latestRedirect?.uri.toString();
    nextSession?.addListener(_onPaymentLink);
  }

  void _onPaymentLink() {
    final redirect = _paymentLinks?.latestRedirect;
    if (redirect == null || redirect.uri.toString() == _lastPaymentLink) return;
    _lastPaymentLink = redirect.uri.toString();
    final orderCode = _checkout?.orderCode;
    if (redirect.orderCode != null &&
        orderCode != null &&
        redirect.orderCode != orderCode) {
      return;
    }
    _externalResultReceived = true;
    _pollTimer?.cancel();
  }

  Future<void> _createCheckout() async {
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final checkout = await widget.billing.createCheckout(widget.attempt);
      if (!mounted) return;
      setState(() {
        _checkout = checkout;
        _creating = false;
      });
      await _checkPayment();
      if (mounted && !_resultOpening && !_externalResultReceived) {
        _pollTimer = Timer.periodic(
          const Duration(seconds: 4),
          (_) => unawaited(_checkPayment()),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = userError(error);
      });
    }
  }

  Future<void> _checkPayment({bool manual = false}) async {
    final checkout = _checkout;
    if (!mounted || checkout == null || _checking || _resultOpening) return;
    if (!widget.account.isCurrent) {
      setState(() => _error = 'Phiên đăng nhập đã thay đổi. Hãy đăng nhập lại.');
      _pollTimer?.cancel();
      return;
    }
    setState(() => _checking = true);
    try {
      final payment = await widget.billing.getPayment(checkout.orderCode);
      if (!mounted) return;
      if (_error != null) setState(() => _error = null);
      if (payment.status != PaymentStatus.pending) {
        if (!_externalResultReceived) _openResult(checkout.orderCode);
      } else if (manual) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('PayOS chưa xác nhận giao dịch. Hãy đợi và kiểm tra lại.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = userError(error));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _openResult(int orderCode) {
    if (_resultOpening || !mounted) return;
    _resultOpening = true;
    _pollTimer?.cancel();
    unawaited(
      Navigator.of(context).pushAndRemoveUntil<void>(
        MaterialPageRoute(
          builder: (_) => PaymentResultScreen(
            account: widget.account,
            billing: widget.billing,
            orderCode: orderCode,
          ),
        ),
        (route) => route.isFirst,
      ),
    );
  }

  Future<void> _openPayOS() async {
    final checkout = _checkout;
    if (checkout == null || _opening) return;
    setState(() {
      _opening = true;
      _error = null;
    });
    try {
      final opened = await widget.billing.openCheckout(checkout);
      if (!mounted) return;
      if (!opened) {
        setState(() => _error = 'Không thể mở trang PayOS. Hãy thử lại.');
      }
    } catch (error) {
      if (mounted) setState(() => _error = userError(error));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _paymentLinks?.removeListener(_onPaymentLink);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final checkout = _checkout;
    final qrPayload = checkout?.qrCode?.trim();
    return Scaffold(
      appBar: AppBar(title: const Text('Thanh toán PayOS')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Text(
            widget.tier.name,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Quét mã bằng ứng dụng ngân hàng để hoàn tất thanh toán.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          if (_creating) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 18),
            const Center(child: Text('Đang tạo yêu cầu thanh toán...')),
          ] else if (checkout != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text(
                      formatVnd(checkout.amount),
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text('Mã đơn hàng: ${checkout.orderCode}'),
                    if (qrPayload != null && qrPayload.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        child: QrImageView(
                          data: qrPayload,
                          size: 224,
                          backgroundColor: Colors.white,
                          errorCorrectionLevel: QrErrorCorrectLevel.M,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Mở ứng dụng ngân hàng, quét mã và xác nhận đúng số tiền.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ] else ...[
                      const SizedBox(height: 16),
                      const Text(
                        'Mã QR chưa có sẵn. Mở trang PayOS để chọn phương thức thanh toán.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _opening ? null : _openPayOS,
              icon: const Icon(Icons.open_in_new_rounded),
              label: Text(_opening ? 'Đang mở PayOS...' : 'Mở trang thanh toán PayOS'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _checking || _resultOpening
                  ? null
                  : () => _checkPayment(manual: true),
              child: Text(_checking ? 'Đang kiểm tra...' : 'Tôi đã thanh toán'),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.success,
                  ),
                ),
                const SizedBox(width: 8),
                const Text('Tự động kiểm tra trạng thái giao dịch'),
              ],
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            _CheckoutError(message: _error!),
            if (checkout == null && !_creating) ...[
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _createCheckout,
                child: const Text('Thử tạo lại'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _CheckoutError extends StatelessWidget {
  final String message;

  const _CheckoutError({required this.message});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.errorContainer,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Icon(
          Icons.error_outline_rounded,
          color: Theme.of(context).colorScheme.error,
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(message)),
      ],
    ),
  );
}
