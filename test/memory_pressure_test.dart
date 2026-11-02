import 'dart:typed_data';

import 'package:anisere/core/memory/memory_pressure_handler.dart';
import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/bdix/data/bdix_searcher.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _CountingSearcher extends BdixSearcher {
  _CountingSearcher()
      : super(client: MockClient((http.Request request) async => http.Response('', 404)));

  int cleared = 0;

  @override
  void clearCache() {
    cleared++;
    super.clearCache();
  }
}

void main() {
  testWidgets('a low-memory warning clears the BDIX caches', (WidgetTester tester) async {
    final _CountingSearcher searcher = _CountingSearcher();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [bdixSearcherProvider.overrideWithValue(searcher)],
        child: const MemoryPressureHandler(child: SizedBox.shrink()),
      ),
    );

    // The same message the operating system sends through the engine.
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/system',
      const JSONMessageCodec().encodeMessage(<String, dynamic>{'type': 'memoryPressure'}),
      (ByteData? data) {},
    );
    await tester.pump();

    expect(searcher.cleared, 1);
  });
}
