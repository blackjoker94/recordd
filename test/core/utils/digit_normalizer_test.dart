import 'package:flutter_test/flutter_test.dart';
import 'package:recordd/core/utils/digit_normalizer.dart';

void main() {
  test('normalizeAsciiDigits converts Eastern Arabic and Persian digits', () {
    expect(normalizeAsciiDigits('٠١٢٣٤٥٦٧٨٩'), '0123456789');
    expect(normalizeAsciiDigits('۰۱۲۳۴۵۶۷۸۹'), '0123456789');
    expect(normalizeAsciiDigits('٣٧٨-٩١'), '378-91');
    expect(normalizeAsciiDigits('+20 100 123'), '+20 100 123');
  });

  test('isSixAsciiDigits validates strictly 6 ASCII digits', () {
    expect(isSixAsciiDigits('123456'), isTrue);
    expect(isSixAsciiDigits('12345'), isFalse);
    expect(isSixAsciiDigits('1234567'), isFalse);
    expect(isSixAsciiDigits('12345a'), isFalse);
    expect(isSixAsciiDigits('١٢٣٤٥٦'), isFalse);
  });
}
