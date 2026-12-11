import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/sources/application/source_session.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:anisere/features/sources/presentation/source_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_source.dart';

void main() {
  testWidgets('shows a button per source and switches when one is tapped', (WidgetTester tester) async {
    final FakeSource alpha = FakeSource('alpha', priority: 1, streams: <SourceStream>[fakeStream('a1')]);
    final FakeSource beta = FakeSource(
      'beta',
      priority: 2,
      streams: <SourceStream>[fakeStream('b1'), fakeStream('b2')],
    );
    final SourceSession session = SourceSession(
      media: demoMedia,
      providers: <SourceProvider>[beta, alpha],
    );
    addTearDown(session.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(body: SourceBar(session: session)),
      ),
    );

    expect(find.text('alpha'), findsOneWidget);
    expect(find.text('beta'), findsOneWidget);
    expect(find.textContaining('Files'), findsNothing);

    await tester.tap(find.text('beta'));
    await tester.pump();
    await tester.pump();

    expect(session.currentId, 'beta');
    expect(find.text('Files (2)'), findsOneWidget);
  });

  testWidgets('shows Download chip when onDownload is provided and stream is not embed',
      (WidgetTester tester) async {
    final FakeSource alpha = FakeSource('alpha', priority: 1, streams: <SourceStream>[fakeStream('a1')]);
    final SourceSession session = SourceSession(
      media: demoMedia,
      providers: <SourceProvider>[alpha],
    );
    addTearDown(session.dispose);

    bool tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: SourceBar(
            session: session,
            onDownload: () => tapped = true,
          ),
        ),
      ),
    );

    await tester.tap(find.text('alpha'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Download'), findsOneWidget);
    await tester.tap(find.text('Download'));
    expect(tapped, isTrue);
  });

  testWidgets('a source with SUB and DUB shows in a SUB row and a DUB row', (WidgetTester tester) async {
    final FakeSource nest = FakeSource(
      'nest',
      priority: 1,
      instant: true,
      streams: const <SourceStream>[
        SourceStream(label: 'Sub', url: 'https://x/sub', isEmbed: true, audio: 'sub'),
        SourceStream(label: 'Dub', url: 'https://x/dub', isEmbed: true, audio: 'dub'),
      ],
    );
    final SourceSession session = SourceSession(media: demoMedia, providers: <SourceProvider>[nest]);
    addTearDown(session.dispose);
    await session.autoStart();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(body: SourceBar(session: session)),
      ),
    );

    expect(find.text('SUB'), findsOneWidget);
    expect(find.text('DUB'), findsOneWidget);
    expect(find.text('nest'), findsNWidgets(2));
    expect(session.currentAudio, 'sub');

    // The second button belongs to the DUB row.
    await tester.tap(find.text('nest').last);
    await tester.pump();
    await tester.pump();

    expect(session.currentAudio, 'dub');
  });
}
