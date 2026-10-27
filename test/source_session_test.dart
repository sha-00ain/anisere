import 'dart:async';

import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/sources/application/source_session.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_source.dart';

void main() {
  test('autoStart tries sources by priority and plays the first one that works', () async {
    final FakeSource failing = FakeSource('a', priority: 5, error: const ApiException('nope'));
    final FakeSource empty = FakeSource('b', priority: 10);
    final FakeSource good = FakeSource('c', priority: 20, streams: <SourceStream>[fakeStream('c1')]);
    final FakeSource unused = FakeSource('d', priority: 30, streams: <SourceStream>[fakeStream('d1')]);
    final SourceSession session = SourceSession(
      media: demoMedia,
      providers: <SourceProvider>[unused, good, empty, failing],
    );
    addTearDown(session.dispose);

    await session.autoStart();

    expect(session.providers.map((SourceProvider p) => p.id), <String>['a', 'b', 'c', 'd']);
    expect(session.currentId, 'c');
    expect(session.currentStream?.url, 'c1');
    expect(session.statusOf('a'), SourceStatus.failed);
    expect(session.errorOf('a'), 'nope');
    expect(session.statusOf('b'), SourceStatus.failed);
    expect(session.errorOf('b'), 'Nothing found');
    expect(session.statusOf('c'), SourceStatus.ready);
    expect(session.statusOf('d'), SourceStatus.idle);
    expect(unused.calls, 0);
  });

  test('a source that is too slow is marked timed out and the next one is used', () async {
    final FakeSource slow = FakeSource(
      'slow',
      priority: 1,
      delay: const Duration(milliseconds: 300),
      timeout: const Duration(milliseconds: 20),
      streams: <SourceStream>[fakeStream('slow1')],
    );
    final FakeSource fast = FakeSource('fast', priority: 2, streams: <SourceStream>[fakeStream('fast1')]);
    final SourceSession session = SourceSession(media: demoMedia, providers: <SourceProvider>[slow, fast]);
    addTearDown(session.dispose);

    await session.autoStart();

    expect(session.statusOf('slow'), SourceStatus.failed);
    expect(session.errorOf('slow'), 'Timed out');
    expect(session.currentId, 'fast');
  });

  test('sources that do not support the title are left out', () {
    final SourceSession session = SourceSession(
      media: demoMedia,
      providers: <SourceProvider>[FakeSource('x', supported: false), FakeSource('y')],
    );
    addTearDown(session.dispose);

    expect(session.providers.map((SourceProvider p) => p.id), <String>['y']);
  });

  test('select switches by hand and tries a failed source again', () async {
    final FakeSource a = FakeSource('a', priority: 1, streams: <SourceStream>[fakeStream('a1')]);
    final FakeSource b = FakeSource('b', priority: 2, streams: <SourceStream>[fakeStream('b1')]);
    final FakeSource broken = FakeSource('broken', priority: 3, error: const ApiException('down'));
    final SourceSession session = SourceSession(media: demoMedia, providers: <SourceProvider>[a, b, broken]);
    addTearDown(session.dispose);
    await session.autoStart();

    await session.select('b');
    expect(session.currentId, 'b');
    expect(session.currentStream?.url, 'b1');

    await session.select('broken');
    expect(session.currentId, 'b');
    expect(session.statusOf('broken'), SourceStatus.failed);
    await session.select('broken');
    expect(broken.calls, 2);
  });

  test('a source the user picked while another was still being checked wins', () async {
    final FakeSource slow = FakeSource(
      'a',
      priority: 1,
      delay: const Duration(milliseconds: 40),
      streams: <SourceStream>[fakeStream('a1')],
    );
    final FakeSource quick = FakeSource('b', priority: 2, streams: <SourceStream>[fakeStream('b1')]);
    final SourceSession session = SourceSession(media: demoMedia, providers: <SourceProvider>[slow, quick]);
    addTearDown(session.dispose);

    final Future<void> auto = session.autoStart();
    await session.select('b');
    await auto;
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(session.currentId, 'b');
  });

  test('reportFailure moves on to the next working source', () async {
    final FakeSource a = FakeSource('a', priority: 1, streams: <SourceStream>[fakeStream('a1')]);
    final FakeSource b = FakeSource('b', priority: 2, error: const ApiException('no luck'));
    final FakeSource c = FakeSource('c', priority: 3, streams: <SourceStream>[fakeStream('c1')]);
    final SourceSession session = SourceSession(media: demoMedia, providers: <SourceProvider>[a, b, c]);
    addTearDown(session.dispose);
    await session.autoStart();
    expect(session.currentId, 'a');

    await session.reportFailure();

    expect(session.statusOf('a'), SourceStatus.failed);
    expect(session.errorOf('a'), 'Playback failed');
    expect(session.statusOf('b'), SourceStatus.failed);
    expect(session.currentId, 'c');
    expect(session.allFailed, isFalse);
  });

  test('when the last source fails too, the current source stays and allFailed is true', () async {
    final FakeSource a = FakeSource('a', priority: 1, streams: <SourceStream>[fakeStream('a1')]);
    final FakeSource b = FakeSource('b', priority: 2, streams: <SourceStream>[fakeStream('b1')]);
    final SourceSession session = SourceSession(media: demoMedia, providers: <SourceProvider>[a, b]);
    addTearDown(session.dispose);
    await session.autoStart();

    await session.reportFailure();
    expect(session.currentId, 'b');
    await session.reportFailure();

    expect(session.currentId, 'b');
    expect(session.currentStream?.url, 'b1');
    expect(session.allFailed, isTrue);
  });

  test('selectStream changes the file and ignores bad indexes', () async {
    final FakeSource a = FakeSource(
      'a',
      streams: <SourceStream>[fakeStream('e1'), fakeStream('e2'), fakeStream('e3')],
    );
    final SourceSession session = SourceSession(media: demoMedia, providers: <SourceProvider>[a]);
    addTearDown(session.dispose);
    await session.autoStart();

    session.selectStream(2);
    expect(session.currentStream?.url, 'e3');
    session.selectStream(9);
    session.selectStream(-1);
    expect(session.currentStream?.url, 'e3');
    expect(session.streamIndex, 2);
  });

  test('listeners are told about changes and a disposed session stays quiet', () async {
    final FakeSource slow = FakeSource(
      'a',
      delay: const Duration(milliseconds: 30),
      streams: <SourceStream>[fakeStream('a1')],
    );
    final SourceSession session = SourceSession(media: demoMedia, providers: <SourceProvider>[slow]);
    int notifications = 0;
    session.addListener(() => notifications++);

    unawaited(session.autoStart());
    session.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(notifications, greaterThan(0));
  });

  test('reportFailure tries the same video on another server before leaving the source', () async {
    final FakeSource a = FakeSource(
      'a',
      priority: 1,
      streams: const <SourceStream>[
        SourceStream(label: 'x on server 1', url: 'x1', group: 'x'),
        SourceStream(label: 'x on server 2', url: 'x2', group: 'x'),
        SourceStream(label: 'y on server 1', url: 'y1', group: 'y'),
      ],
    );
    final FakeSource b = FakeSource('b', priority: 2, streams: <SourceStream>[fakeStream('b1')]);
    final SourceSession session = SourceSession(media: demoMedia, providers: <SourceProvider>[a, b]);
    addTearDown(session.dispose);
    await session.autoStart();
    expect(session.currentStream?.url, 'x1');

    await session.reportFailure();
    expect(session.currentId, 'a');
    expect(session.currentStream?.url, 'x2');
    expect(session.statusOf('a'), SourceStatus.ready);

    await session.reportFailure();
    expect(session.statusOf('a'), SourceStatus.failed);
    expect(session.currentId, 'b');
  });

  test('streams without a group are not mirrors', () async {
    final FakeSource a = FakeSource(
      'a',
      priority: 1,
      streams: <SourceStream>[fakeStream('a1'), fakeStream('a2')],
    );
    final FakeSource b = FakeSource('b', priority: 2, streams: <SourceStream>[fakeStream('b1')]);
    final SourceSession session = SourceSession(media: demoMedia, providers: <SourceProvider>[a, b]);
    addTearDown(session.dispose);
    await session.autoStart();

    await session.reportFailure();

    expect(session.currentId, 'b');
  });
}
