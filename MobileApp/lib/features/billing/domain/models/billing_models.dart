import 'dart:convert';

enum PaymentStatus { pending, success, failed, cancelled }

enum SubscriptionStatus { active, scheduled, expired, cancelled, replaced }

class TierModel {
  final int id;
  final String code;
  final String name;
  final String? description;
  final double price;
  final int durationDays;
  final List<String> features;
  final Map<String, dynamic> limits;
  final bool? isActive;

  const TierModel({
    required this.id,
    required this.code,
    required this.name,
    required this.price,
    required this.durationDays,
    required this.features,
    required this.limits,
    this.description,
    this.isActive,
  });

  factory TierModel.fromJson(Map<String, dynamic> json) {
    final features = _decodeJsonField(json['featuresJson'], 'featuresJson');
    final limits = _decodeJsonField(json['limitsJson'], 'limitsJson');
    if (features != null && features is! List) {
      throw const FormatException('featuresJson must decode to a JSON array');
    }
    if (limits != null && limits is! Map) {
      throw const FormatException('limitsJson must decode to a JSON object');
    }
    final featureValues = (features as List<dynamic>? ?? const []);
    if (featureValues.any((value) => value is! String)) {
      throw const FormatException('featuresJson entries must be strings');
    }

    return TierModel(
      id: _requiredInt(json, 'id'),
      code: _requiredString(json, 'code'),
      name: _requiredString(json, 'name'),
      description: json['description'] as String?,
      price: _requiredNumber(json, 'price').toDouble(),
      durationDays: _requiredInt(json, 'durationDays'),
      features: List<String>.unmodifiable(featureValues.cast<String>()),
      limits: Map<String, dynamic>.unmodifiable(
        Map<String, dynamic>.from(limits as Map? ?? const {}),
      ),
      isActive: json['isActive'] as bool?,
    );
  }
}

class CheckoutResponseModel {
  final int orderCode;
  final double amount;
  final String checkoutUrl;
  final String? qrCode;
  final String? description;
  final DateTime? expiresAt;

  const CheckoutResponseModel({
    required this.orderCode,
    required this.amount,
    required this.checkoutUrl,
    this.qrCode,
    this.description,
    this.expiresAt,
  });

  factory CheckoutResponseModel.fromJson(Map<String, dynamic> json) =>
      CheckoutResponseModel(
        orderCode: _requiredInt(json, 'orderCode'),
        amount: _requiredNumber(json, 'amount').toDouble(),
        checkoutUrl: _requiredString(json, 'checkoutUrl'),
        qrCode: json['qrCode'] as String?,
        description: json['description'] as String?,
        expiresAt: _optionalDateTime(json['expiresAt'], 'expiresAt'),
      );
}

class PaymentTransactionModel {
  final int orderCode;
  final String userId;
  final int tierId;
  final double amount;
  final String provider;
  final String? paymentReference;
  final PaymentStatus status;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const PaymentTransactionModel({
    required this.orderCode,
    required this.userId,
    required this.tierId,
    required this.amount,
    required this.provider,
    required this.status,
    this.paymentReference,
    this.createdAt,
    this.updatedAt,
  });

  factory PaymentTransactionModel.fromJson(Map<String, dynamic> json) =>
      PaymentTransactionModel(
        orderCode: _requiredInt(json, 'orderCode'),
        userId: _requiredString(json, 'userId'),
        tierId: _requiredInt(json, 'tierId'),
        amount: _requiredNumber(json, 'amount').toDouble(),
        provider: _requiredString(json, 'provider'),
        paymentReference: json['paymentReference'] as String?,
        status: _paymentStatus(json['status']),
        createdAt: _optionalDateTime(json['createdAt'], 'createdAt'),
        updatedAt: _optionalDateTime(json['updatedAt'], 'updatedAt'),
      );
}

class UserSubscriptionModel {
  final int id;
  final String userId;
  final TierModel tier;
  final SubscriptionStatus status;
  final DateTime startDate;
  final DateTime endDate;
  final bool autoRenew;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const UserSubscriptionModel({
    required this.id,
    required this.userId,
    required this.tier,
    required this.status,
    required this.startDate,
    required this.endDate,
    required this.autoRenew,
    this.createdAt,
    this.updatedAt,
  });

  DateTime get expiresAt => endDate;

  factory UserSubscriptionModel.fromJson(Map<String, dynamic> json) {
    final tierJson = json['tier'];
    if (tierJson is! Map<String, dynamic>) {
      throw const FormatException('tier must be an object');
    }
    return UserSubscriptionModel(
      id: _requiredInt(json, 'id'),
      userId: _requiredString(json, 'userId'),
      tier: TierModel.fromJson(tierJson),
      status: _subscriptionStatus(json['status']),
      startDate: _requiredDateTime(json['startDate'], 'startDate'),
      endDate: _requiredDateTime(json['endDate'], 'endDate'),
      autoRenew: json['autoRenew'] as bool? ?? false,
      createdAt: _optionalDateTime(json['createdAt'], 'createdAt'),
      updatedAt: _optionalDateTime(json['updatedAt'], 'updatedAt'),
    );
  }
}

Object? _decodeJsonField(Object? value, String field) {
  if (value == null || value == '') return null;
  if (value is! String) {
    throw FormatException('$field must be a JSON string');
  }
  try {
    return jsonDecode(value);
  } on FormatException {
    throw FormatException('$field contains invalid JSON');
  }
}

int _requiredInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is int) return value;
  if (value is num && value.isFinite && value == value.toInt()) {
    return value.toInt();
  }
  throw FormatException('$key must be an integer');
}

num _requiredNumber(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is num && value.isFinite) return value;
  throw FormatException('$key must be a number');
}

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is String && value.isNotEmpty) return value;
  throw FormatException('$key must be a non-empty string');
}

DateTime _requiredDateTime(Object? value, String key) {
  final parsed = _optionalDateTime(value, key);
  if (parsed == null) throw FormatException('$key must be a date-time string');
  return parsed;
}

DateTime? _optionalDateTime(Object? value, String key) {
  if (value == null) return null;
  if (value is! String) {
    throw FormatException('$key must be a date-time string');
  }
  try {
    final hasTimezone = RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(value);
    return DateTime.parse(hasTimezone ? value : '${value}Z').toUtc();
  } on FormatException {
    throw FormatException('$key is not a valid date-time');
  }
}

PaymentStatus _paymentStatus(Object? value) {
  return switch (value) {
    'PENDING' => PaymentStatus.pending,
    'SUCCESS' => PaymentStatus.success,
    'FAILED' => PaymentStatus.failed,
    'CANCELLED' => PaymentStatus.cancelled,
    _ => throw const FormatException('Unsupported payment status'),
  };
}

SubscriptionStatus _subscriptionStatus(Object? value) {
  return switch (value) {
    'ACTIVE' => SubscriptionStatus.active,
    'SCHEDULED' => SubscriptionStatus.scheduled,
    'EXPIRED' => SubscriptionStatus.expired,
    'CANCELLED' => SubscriptionStatus.cancelled,
    'REPLACED' => SubscriptionStatus.replaced,
    _ => throw const FormatException('Unsupported subscription status'),
  };
}
