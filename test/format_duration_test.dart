import 'package:anisere/core/utils/format_duration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formats minutes and seconds', () {
    expect(formatDuration(Duration.zero), '00:00');
    expect(formatDuration(const Duration(seconds: 65)), '01:05');
  });

  test('formats hours', () {
    expect(formatDuration(const Duration(hours: 1, minutes: 2, seconds: 5)), '1:02:05');
  });

  test('treats negative durations as zero', () {
    expect(formatDuration(const Duration(seconds: -5)), '00:00');
  });
}
