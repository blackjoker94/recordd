import 'package:flutter_test/flutter_test.dart';
import 'package:recordd/core/utils/duration_formatter.dart';

void main() {
  test('formats zero duration as 00:00', () {
    expect(formatDuration(Duration.zero), '00:00');
  });

  test('formats seconds under one minute', () {
    expect(formatDuration(const Duration(seconds: 45)), '00:45');
  });

  test('formats minutes and seconds with leading zeros', () {
    expect(formatDuration(const Duration(minutes: 3, seconds: 9)), '03:09');
  });

  test('formats durations over one hour', () {
    expect(
      formatDuration(const Duration(hours: 1, minutes: 5, seconds: 2)),
      '1:05:02',
    );
  });

  test('clamps negative durations to 00:00', () {
    expect(formatDuration(const Duration(seconds: -10)), '00:00');
  });
}
