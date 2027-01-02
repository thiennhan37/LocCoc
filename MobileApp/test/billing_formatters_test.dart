import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/billing/presentation/billing_formatters.dart';

void main() {
  test('translates tier limit keys into customer-facing Vietnamese labels', () {
    expect(billingLabel('maxFriends'), 'Bạn bè ghim tối đa');
    expect(billingLabel('historyDays'), 'Lưu lịch sử');
    expect(billingLabel('maxMomentsPerDay'), 'Khoảnh khắc/ngày');
  });

  test('formats limit values and hides the unlimited sentinel', () {
    expect(billingValue(100, key: 'maxFriends'), '100 bạn');
    expect(billingValue(15, key: 'maxVideoSeconds'), '15 giây');
    expect(billingValue(20, key: 'maxMomentsPerDay'), '20');
    expect(billingValue(-1, key: 'historyDays'), 'Lưu vĩnh viễn');
    expect(billingValue(-1, key: 'maxMomentsPerDay'), 'Không giới hạn');
    expect(billingValue(null, key: 'cloudStorageGb'), 'Chưa cấu hình');
  });
}
