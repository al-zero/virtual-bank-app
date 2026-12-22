import 'package:flutter_test/flutter_test.dart';
import 'package:virtual_bank_app/shared/format.dart';

void main() {
  test('yen shows no decimals, other currencies show two', () {
    expect(formatAmount(1500, 'JPY'), '1,500');
    expect(formatAmount(1500, 'CNY'), '1,500.00');
    expect(formatAmount(1234.5), '1,234.50');
  });

  test('a fraction of a yen is refused', () {
    expect(decimalsProblem(10.5, 'JPY'), isNotNull);
    expect(decimalsProblem(10, 'JPY'), isNull);
    expect(decimalsProblem(10.5, 'GBP'), isNull);
  });

  test('conversions round down to the cent, or the whole yen', () {
    expect(convertAmount(100, 0.2723, 'USD'), 27.23);
    expect(convertAmount(9.99, 161.649079, 'JPY'), 1614);
    expect(formatRate(0.00618624), '0.006186');
    expect(formatRate(3.6725), '3.6725');
  });
}
