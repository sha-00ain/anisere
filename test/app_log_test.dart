import 'package:anisere/core/diagnostics/app_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(AppLog.clear);
  tearDown(AppLog.clear);

  test('add keeps messages with a time stamp', () {
    AppLog.add('first');
    AppLog.add('second');

    expect(AppLog.lines.length, 2);
    expect(AppLog.lines.first, endsWith('first'));
    expect(RegExp(r'^\d{4}-\d{2}-\d{2}T').hasMatch(AppLog.lines.first), isTrue);
    expect(AppLog.text, contains('second'));
  });

  test('only the last maxLines messages are kept', () {
    for (int i = 0; i < AppLog.maxLines + 50; i++) {
      AppLog.add('message $i');
    }

    expect(AppLog.lines.length, AppLog.maxLines);
    expect(AppLog.lines.first, endsWith('message 50'));
    expect(AppLog.lines.last, endsWith('message ${AppLog.maxLines + 49}'));
  });

  test('lines cannot be changed from outside, clear empties the log', () {
    AppLog.add('x');

    expect(() => AppLog.lines.add('y'), throwsUnsupportedError);
    AppLog.clear();
    expect(AppLog.lines, isEmpty);
    expect(AppLog.text, '');
  });
}
