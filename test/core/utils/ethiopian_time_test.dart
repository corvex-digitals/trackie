import 'package:flutter_test/flutter_test.dart';
import 'package:trackie/core/utils/ethiopian_time.dart';

void main() {
  test('hours count from 6:00 and 18:00', () {
    expect(EthiopianTime.fromMinuteOfDay(9 * 60),
        const EthiopianTime(3, 0, EthiopianPeriod.morning));
    expect(EthiopianTime.fromMinuteOfDay(6 * 60),
        const EthiopianTime(12, 0, EthiopianPeriod.morning));
    expect(EthiopianTime.fromMinuteOfDay(13 * 60 + 30),
        const EthiopianTime(7, 30, EthiopianPeriod.afternoon));
    expect(EthiopianTime.fromMinuteOfDay(18 * 60),
        const EthiopianTime(12, 0, EthiopianPeriod.evening));
    expect(EthiopianTime.fromMinuteOfDay(0),
        const EthiopianTime(6, 0, EthiopianPeriod.night));
    expect(EthiopianTime.fromMinuteOfDay(5 * 60 + 59),
        const EthiopianTime(11, 59, EthiopianPeriod.night));
  });

  test('round-trips every minute of the day', () {
    for (var m = 0; m < 24 * 60; m++) {
      expect(EthiopianTime.fromMinuteOfDay(m).toMinuteOfDay(), m);
    }
  });

  test('formats in Amharic and English', () {
    final t = EthiopianTime.fromMinuteOfDay(9 * 60 + 5);
    expect(t.format(amharic: true), 'ጠዋት 3:05');
    expect(t.format(amharic: false), '3:05 morning');
  });
}
