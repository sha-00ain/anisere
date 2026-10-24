import 'package:anisere/core/utils/format_bytes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatBytes picks a readable unit', () {
    expect(formatBytes(0), '0 B');
    expect(formatBytes(1023), '1023 B');
    expect(formatBytes(1024), '1.0 KB');
    expect(formatBytes(1536), '1.5 KB');
    expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
    expect(formatBytes(150 * 1024 * 1024), '150 MB');
    expect(formatBytes(3 * 1024 * 1024 * 1024), '3.0 GB');
  });

  test('formatSpeed adds a per second suffix', () {
    expect(formatSpeed(2048), '2.0 KB/s');
  });
}
