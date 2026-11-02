import 'dart:io';

import 'package:anisere/core/cache/image_cache_providers.dart';
import 'package:anisere/core/cache/image_disk_cache.dart';
import 'package:anisere/core/diagnostics/app_log.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// An image cache that reports a fixed size and does not touch the disk.
class _FakeImageCache extends ImageDiskCache {
  _FakeImageCache()
      : super(
          client: MockClient((http.Request request) async => http.Response('', 404)),
          directory: Directory('unused_cache_folder'),
        );

  int cleared = 0;

  @override
  Future<int> sizeOnDisk() async => 5 * 1024 * 1024;

  @override
  Future<int> clear() async {
    cleared++;
    return 5 * 1024 * 1024;
  }
}

Widget _app(_FakeImageCache cache) {
  return ProviderScope(
    overrides: [imageDiskCacheProvider.overrideWithValue(cache)],
    child: MaterialApp(theme: AppTheme.dark(), home: const SettingsScreen()),
  );
}

void main() {
  setUp(AppLog.clear);
  tearDown(AppLog.clear);

  testWidgets('shows the version, the image cache size and the log size', (WidgetTester tester) async {
    await tester.pumpWidget(_app(_FakeImageCache()));
    await tester.pump();

    expect(find.text('Version'), findsOneWidget);
    expect(find.text('dev'), findsOneWidget);
    expect(find.text('5.0 MB on disk'), findsOneWidget);
    expect(find.text('0 entries'), findsOneWidget);
  });

  testWidgets('counts log entries', (WidgetTester tester) async {
    AppLog.add('one');

    await tester.pumpWidget(_app(_FakeImageCache()));
    await tester.pump();

    expect(find.text('1 entry'), findsOneWidget);
  });

  testWidgets('Clear empties the image cache and says how much was freed', (WidgetTester tester) async {
    final _FakeImageCache cache = _FakeImageCache();
    await tester.pumpWidget(_app(cache));
    await tester.pump();

    await tester.tap(find.text('Clear').first);
    await tester.pump();
    await tester.pump();

    expect(cache.cleared, 1);
    expect(find.text('Freed 5.0 MB.'), findsOneWidget);
  });

  testWidgets('the BDIX Clear button confirms', (WidgetTester tester) async {
    await tester.pumpWidget(_app(_FakeImageCache()));
    await tester.pump();

    await tester.tap(find.text('Clear').at(1));
    await tester.pump();

    expect(find.text('BDIX caches cleared.'), findsOneWidget);
  });
}
