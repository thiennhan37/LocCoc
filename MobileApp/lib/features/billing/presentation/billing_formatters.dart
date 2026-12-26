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
  const limitLabels = {
    'maxfriends': 'Bạn bè ghim tối đa',
    'historydays': 'Lưu lịch sử',
    'cloudstoragegb': 'Lưu trữ đám mây',
    'maxvideoseconds': 'Thời lượng video tối đa',
    'maxmomentsperday': 'Khoảnh khắc/ngày',
  };
  final normalizedKey = value
      .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
      .toLowerCase();
  final limitLabel = limitLabels[normalizedKey];
  if (limitLabel != null) return limitLabel;
  final words = value
      .replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'),
        (match) => '${match[1]} ${match[2]}',
      )
      .replaceAll(RegExp(r'[_-]+'), ' ')
      .trim();
  if (words.isEmpty) return value;
  return words[0].toUpperCase() + words.substring(1);
}

String billingValue(Object? value, {String? key}) {
  if (value is bool) return value ? 'Có' : 'Không';
  if (value == null) return 'Chưa cấu hình';
  if (value is num) {
    final normalizedKey = (key ?? '')
        .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
        .toLowerCase();
    if (value == -1) {
      return normalizedKey == 'historydays'
          ? 'Lưu vĩnh viễn'
          : 'Không giới hạn';
    }
    return switch (normalizedKey) {
      'maxfriends' => '$value bạn',
      'historydays' => '$value ngày',
      'cloudstoragegb' => '$value GB',
      'maxvideoseconds' => '$value giây',
      'maxmomentsperday' => value.toString(),
      _ => value.toString(),
    };
  }
  return value.toString();
}
