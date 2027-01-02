import 'dart:async';
import 'dart:io' show SocketException;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../auth/data/services/auth_api_client.dart';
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
  Timer? _countdownTimer;
  Duration? _timeRemaining;
  String? _error;
  bool _creating = true;
  bool _checking = false;
  bool _cancelling = false;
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
      _startExpiryCountdown(checkout.expiresAt);
      await _checkPayment();
      _startPolling();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = _paymentError(error);
      });
    }
  }

  void _startExpiryCountdown(DateTime? expiresAt) {
    if (expiresAt == null) return;
    void updateRemaining() {
      if (!mounted) return;
      final remaining = expiresAt.difference(DateTime.now().toUtc());
      setState(() {
        _timeRemaining = remaining.isNegative ? Duration.zero : remaining;
      });
      if (remaining <= Duration.zero) {
        _countdownTimer?.cancel();
      }
    }

    updateRemaining();
    if ((_timeRemaining ?? Duration.zero) > Duration.zero) {
      _countdownTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => updateRemaining(),
      );
    }
  }

  Future<void> _checkPayment({bool manual = false}) async {
    final checkout = _checkout;
    if (!mounted ||
        checkout == null ||
        _checking ||
        _cancelling ||
        _resultOpening) {
      return;
    }
    if (!widget.account.isCurrent) {
      setState(
        () => _error = 'Phiên đăng nhập đã thay đổi. Hãy đăng nhập lại.',
      );
      _pollTimer?.cancel();
      return;
    }
    setState(() => _checking = true);
    try {
      final payment = await widget.billing.getPayment(
        checkout.orderCode,
        verifyProvider: manual,
      );
      if (!mounted) return;
      if (_error != null) setState(() => _error = null);
      if (payment.status != PaymentStatus.pending) {
        if (!_externalResultReceived) _openResult(checkout.orderCode);
      } else if (manual) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'PayOS chưa xác nhận giao dịch. Hãy đợi và kiểm tra lại.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = _paymentError(error));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _startPolling() {
    if (!mounted ||
        _checkout == null ||
        _resultOpening ||
        _externalResultReceived ||
        _pollTimer?.isActive == true) {
      return;
    }
    _pollTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => unawaited(_checkPayment()),
    );
  }

  Future<void> _cancelPayment() async {
    final checkout = _checkout;
    if (checkout == null || _checking || _cancelling || _resultOpening) return;

    setState(() {
      _cancelling = true;
      _error = null;
    });
    _pollTimer?.cancel();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hủy giao dịch?'),
        content: const Text(
          'Mã thanh toán này sẽ bị đóng. Nếu bạn đã chuyển tiền, hãy chọn “Tiếp tục thanh toán” để hệ thống tiếp tục đối soát.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Tiếp tục thanh toán'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Hủy giao dịch'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed != true) {
      setState(() => _cancelling = false);
      _startPolling();
      return;
    }

    try {
      final payment = await widget.billing.cancelPayment(checkout.orderCode);
      if (!mounted) return;
      if (payment.status == PaymentStatus.pending) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'PayOS chưa xác nhận hủy giao dịch. Hệ thống vẫn đang kiểm tra trạng thái.',
            ),
          ),
        );
      } else {
        _openResult(checkout.orderCode);
      }
    } catch (error) {
      if (mounted) setState(() => _error = _paymentError(error));
    } finally {
      if (mounted) {
        setState(() => _cancelling = false);
        _startPolling();
      }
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
      if (mounted) setState(() => _error = _paymentError(error));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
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
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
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
                    if (_timeRemaining != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              size: 18,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _timeRemaining == Duration.zero
                                    ? 'Đã hết thời gian thanh toán; đang xác nhận trạng thái đơn hàng.'
                                    : 'Thời gian thanh toán còn ${_formatCountdown(_timeRemaining!)}',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (checkout.expiresAt == null) ...[
                      const SizedBox(height: 12),
                      const _CheckoutError(
                        message:
                            'Máy chủ chưa gửi thời hạn thanh toán. Hãy khởi động lại Payment Service rồi tạo mã QR mới.',
                      ),
                    ],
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
              label: Text(
                _opening ? 'Đang mở PayOS...' : 'Mở trang thanh toán PayOS',
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _checking || _resultOpening
                  ? null
                  : () => _checkPayment(manual: true),
              child: Text(_checking ? 'Đang kiểm tra...' : 'Tôi đã thanh toán'),
            ),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: _checking || _cancelling || _resultOpening
                  ? null
                  : _cancelPayment,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              icon: _cancelling
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cancel_outlined),
              label: Text(_cancelling ? 'Đang xử lý...' : 'Hủy giao dịch'),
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

String _formatCountdown(Duration duration) {
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds.remainder(60);
  return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
}

String _paymentError(Object error) {
  if (error is SocketException || error is http.ClientException) {
    return 'Không kết nối được Gateway (cổng 8080). Hãy khởi động Gateway và Payment Service rồi thử lại.';
  }
  if (error is TimeoutException) {
    return 'Kết nối thanh toán quá thời gian chờ. Hãy kiểm tra Gateway và Payment Service; yêu cầu có thể vẫn đang được xử lý.';
  }
  if (error is FormatException) {
    return 'Phản hồi thanh toán không hợp lệ. Hãy kiểm tra phiên bản Gateway và Payment Service.';
  }
  if (error is AuthApiException && error.statusCode >= 500) {
    return error.statusCode == 502 || error.statusCode == 503
        ? 'PayOS hoặc Payment Service chưa thể tạo liên kết. Hãy kiểm tra cấu hình PayOS và log Payment Service.'
        : 'Máy chủ thanh toán đang gặp lỗi. Hãy kiểm tra log Payment Service rồi thử lại.';
  }
  return userError(error);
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
