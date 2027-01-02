import 'dart:math';

import 'package:url_launcher/url_launcher.dart';

import '../../auth/data/services/auth_api_client.dart';
import '../../auth/domain/models/auth_session.dart';
import '../../../core/constants/api_constants.dart';
import '../../users/data/user_api_client.dart';
import '../domain/models/billing_models.dart';

class CheckoutAttempt {
  final int tierId;
  final String idempotencyKey;

  CheckoutAttempt._(this.tierId, this.idempotencyKey);

  factory CheckoutAttempt.start(int tierId) {
    if (tierId <= 0) throw ArgumentError.value(tierId, 'tierId');
    return CheckoutAttempt._(tierId, _uuidV4());
  }
}

class BillingApiClient {
  final AuthApiClient _authApi;
  final UserApiClient? _userApi;
  AuthSession _session;

  BillingApiClient({
    required AuthApiClient authApi,
    required AuthSession session,
    UserApiClient? userApi,
  }) : _authApi = authApi,
       _userApi = userApi,
       _session = session;

  factory BillingApiClient.forUserApi(UserApiClient userApi) =>
      BillingApiClient(
        authApi: userApi.auth,
        session: userApi.session,
        userApi: userApi,
      );

  void updateSession(AuthSession session) => _session = session;

  Future<Map<String, dynamic>> _request(
    String method,
    String area,
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
  }) {
    final userApi = _userApi;
    if (userApi != null) {
      return userApi.billingRequest(
        method,
        area,
        path,
        body: body,
        idempotencyKey: idempotencyKey,
      );
    }
    return _authApi.billingRequest(
      method,
      area,
      path,
      _session.accessToken,
      body: body,
      idempotencyKey: idempotencyKey,
    );
  }

  Future<List<TierModel>> getAvailableTiers() async {
    final envelope = await _request(
      'GET',
      ApiConstants.subscriptionsArea,
      ApiConstants.subscriptionTiersPath,
    );
    final data = _unwrap(envelope);
    if (data is! List)
      throw const FormatException('Tier data must be an array');
    return data
        .map((item) => TierModel.fromJson(_object(item, 'tier')))
        .toList(growable: false);
  }

  CheckoutAttempt startCheckout(int tierId) => CheckoutAttempt.start(tierId);

  Future<CheckoutResponseModel> createCheckout(CheckoutAttempt attempt) async {
    final envelope = await _request(
      'POST',
      ApiConstants.paymentsArea,
      ApiConstants.createCheckoutPath,
      body: {'tierId': attempt.tierId},
      idempotencyKey: attempt.idempotencyKey,
    );
    return CheckoutResponseModel.fromJson(
      _object(_unwrap(envelope), 'checkout'),
    );
  }

  Future<bool> openCheckout(CheckoutResponseModel checkout) {
    final uri = Uri.tryParse(checkout.checkoutUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException(
        'PayOS checkout URL must be a valid HTTPS URL',
      );
    }
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<PaymentTransactionModel> getPayment(
    int orderCode, {
    bool verifyProvider = false,
  }) async {
    if (orderCode <= 0) throw ArgumentError.value(orderCode, 'orderCode');
    final envelope = await _request(
      'GET',
      ApiConstants.paymentsArea,
      '${ApiConstants.paymentByOrderCodePath(orderCode)}'
          '${verifyProvider ? '?verifyProvider=true' : ''}',
    );
    return PaymentTransactionModel.fromJson(
      _object(_unwrap(envelope), 'payment'),
    );
  }

  Future<PaymentTransactionModel> cancelPayment(int orderCode) async {
    if (orderCode <= 0) throw ArgumentError.value(orderCode, 'orderCode');
    final envelope = await _request(
      'POST',
      ApiConstants.paymentsArea,
      ApiConstants.paymentCancellationPath(orderCode),
    );
    return PaymentTransactionModel.fromJson(
      _object(_unwrap(envelope), 'payment'),
    );
  }

  Future<List<PaymentTransactionModel>> getPaymentHistory({
    int page = 0,
    int size = 20,
  }) async {
    if (page < 0 || size < 1 || size > 100) {
      throw ArgumentError(
        'page must be >= 0 and size must be between 1 and 100',
      );
    }
    final envelope = await _request(
      'GET',
      ApiConstants.paymentsArea,
      '${ApiConstants.paymentHistoryPath}?page=$page&size=$size',
    );
    final data = _object(_unwrap(envelope), 'payment history');
    final content = data['content'];
    if (content is! List) {
      throw const FormatException('Payment history content must be an array');
    }
    return content
        .map(
          (item) => PaymentTransactionModel.fromJson(_object(item, 'payment')),
        )
        .toList(growable: false);
  }

  Future<UserSubscriptionModel?> getCurrentSubscription() async {
    final envelope = await _request(
      'GET',
      ApiConstants.subscriptionsArea,
      ApiConstants.currentSubscriptionPath,
    );
    final data = _unwrap(envelope);
    if (data == null) return null;
    return UserSubscriptionModel.fromJson(_object(data, 'subscription'));
  }

  Future<List<UserSubscriptionModel>> getSubscriptionHistory() async {
    final envelope = await _request(
      'GET',
      ApiConstants.subscriptionsArea,
      ApiConstants.subscriptionHistoryPath,
    );
    final data = _unwrap(envelope);
    if (data is! List) {
      throw const FormatException('Subscription history must be an array');
    }
    return data
        .map(
          (item) => UserSubscriptionModel.fromJson(
            _object(item, 'subscription history item'),
          ),
        )
        .toList(growable: false);
  }

  Object? _unwrap(Map<String, dynamic> envelope) {
    if (envelope['success'] != true || !envelope.containsKey('data')) {
      throw const FormatException(
        'Billing API returned an invalid response envelope',
      );
    }
    return envelope['data'];
  }

  Map<String, dynamic> _object(Object? value, String label) {
    if (value is Map<String, dynamic>) return value;
    throw FormatException('$label must be a JSON object');
  }
}

final Random _secureRandom = Random.secure();

String _uuidV4() {
  final bytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
