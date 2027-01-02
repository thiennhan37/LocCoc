import '../../users/data/user_api_client.dart';

class SubscriptionPlan {
  final int id;
  final String code;
  final String name;
  final String? description;
  final int price;
  final int durationDays;

  SubscriptionPlan.fromJson(Map<String, dynamic> json)
    : this(
        id: json['id'] as int,
        code: json['code'] as String,
        name: json['name'] as String,
        description: json['description'] as String?,
        price: json['price'] as int,
        durationDays: json['durationDays'] as int,
      );

  const SubscriptionPlan({
    required this.id,
    required this.code,
    required this.name,
    this.description,
    required this.price,
    required this.durationDays,
  });
}

class ActiveSubscription {
  final String code;
  final DateTime endDate;

  ActiveSubscription.fromJson(Map<String, dynamic> json)
    : code = _tierCode(
        (json['tier'] as Map<String, dynamic>)['code'] as String,
      ),
      endDate = DateTime.parse(json['endDate'] as String);

  static String _tierCode(String code) => code == 'PRO' ? 'GOLD' : code;
}

class Checkout {
  final int orderCode;
  final String tierCode;
  final String status;
  final int amount;
  final Uri? url;

  Checkout.fromJson(Map<String, dynamic> json)
    : orderCode = json['orderCode'] as int,
      tierCode = json['tierCode'] as String,
      status = json['status'] as String,
      amount = json['amount'] as int,
      url = _hostedUrl(json['checkoutUrl'] as String?);

  bool get isPending => status == 'PENDING';

  static Uri? _hostedUrl(String? value) {
    final url = value == null ? null : Uri.tryParse(value);
    if (url == null) return null;
    if (url.scheme != 'https' ||
        url.host != 'pay.payos.vn' ||
        url.userInfo.isNotEmpty ||
        url.port != 443) {
      throw const FormatException('Invalid PayOS checkout URL');
    }
    return url;
  }
}

class SubscriptionApi {
  final UserApiClient account;
  const SubscriptionApi(this.account);

  Future<List<SubscriptionPlan>> plans() async {
    final response = await account.request(
      'GET',
      'plans',
      area: 'subscriptions',
    );
    return (response['data'] as List)
        .map((row) => SubscriptionPlan.fromJson(row as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<ActiveSubscription?> active() async {
    final response = await account.request('GET', 'me', area: 'subscriptions');
    final data = response['data'] as Map<String, dynamic>?;
    return data == null ? null : ActiveSubscription.fromJson(data);
  }

  Future<Checkout?> current() async {
    final response = await account.request('GET', 'current', area: 'payments');
    final data = response['data'] as Map<String, dynamic>?;
    return data == null ? null : Checkout.fromJson(data);
  }

  Future<Checkout> checkout(int tierId) async {
    final response = await account.request(
      'POST',
      'create-checkout',
      area: 'payments',
      body: {'tierId': tierId},
    );
    return Checkout.fromJson(response['data'] as Map<String, dynamic>);
  }
}
