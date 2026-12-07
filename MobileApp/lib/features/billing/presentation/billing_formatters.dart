String formatVnd(num amount) {
  final digits = amount.round().toString();
  final grouped = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  return '$grouped ₫';
}

String formatBillingDate(DateTime value) {
  final local = value.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  return '$day/$month/${local.year}';
}

String billingLabel(String value) {
  const knownLabels = {
    'hd_quality': 'Chất lượng HD',
    'priority_support': 'Hỗ trợ ưu tiên',
    'ad_free': 'Không quảng cáo',
    'offline_access': 'Dùng ngoại tuyến',
    'unlimited': 'Không giới hạn',
  };
  final known = knownLabels[value.toLowerCase()];
  if (known != null) return known;
  final words = value.replaceAll(RegExp(r'[_-]+'), ' ').trim();
  if (words.isEmpty) return value;
  return words[0].toUpperCase() + words.substring(1);
}

String billingValue(Object? value) {
  if (value is bool) return value ? 'Có' : 'Không';
  return value?.toString() ?? 'Không giới hạn';
}
