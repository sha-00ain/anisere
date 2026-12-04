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

  test('an instant source opens before a slower one, whatever the priorities are', () async {
    final FakeSource search = FakeSource('search', priority: 1, streams: <SourceStream>[fakeStream('s1')]);
    final FakeSource embed = FakeSource(
      'embed',
      priority: 50,
      instant: true,
      streams: <SourceStream>[fakeStream('e1')],
    );
    final SourceSession session = SourceSession(media: demoMedia, providers: <SourceProvider>[search, embed]);
    addTearDown(session.dispose);

    await session.autoStart();

    expect(session.currentId, 'embed');
    expect(search.calls, 0);
  });

  test('the remembered primary source opens first', () async {
    final FakeSource a = FakeSource('a', priority: 1, instant: true, streams: <SourceStream>[fakeStream('a1')]);
    final FakeSource b = FakeSource('b', priority: 2, instant: true, streams: <SourceStream>[fakeStream('b1')]);
    final SourceSession session = SourceSession(
      media: demoMedia,
      providers: <SourceProvider>[a, b],
      preferredId: 'b',
    );
    addTearDown(session.dispose);

    await session.autoStart();

    expect(session.currentId, 'b');
  });

  test('an unknown primary source is ignored', () async {
    final FakeSource a = FakeSource('a', priority: 1, instant: true, streams: <SourceStream>[fakeStream('a1')]);
    final SourceSession session = SourceSession(
      media: demoMedia,
      providers: <SourceProvider>[a],
      preferredId: 'gone',
    );
    addTearDown(session.dispose);

    await session.autoStart();

    expect(session.currentId, 'a');
  });

  test('a failed instant source hands over to the next instant source before a search source', () async {
    final FakeSource first = FakeSource('first', priority: 10, instant: true, streams: <SourceStream>[fakeStream('f1')]);
    final FakeSource second = FakeSource('second', priority: 20, instant: true, streams: <SourceStream>[fakeStream('g1')]);
    final FakeSource search = FakeSource('search', priority: 5, streams: <SourceStream>[fakeStream('s1')]);
    final SourceSession session = SourceSession(
      media: demoMedia,
      providers: <SourceProvider>[search, first, second],
    );
    addTearDown(session.dispose);
    await session.autoStart();
    expect(session.currentId, 'first');

    await session.reportFailure();

    expect(session.currentId, 'second');
    expect(search.calls, 0);
  });

  test('a picked source and a confirmed source are reported, a failed one is reported too', () async {
    final List<String> confirmed = <String>[];
    final List<String> failed = <String>[];
    final FakeSource a = FakeSource('a', priority: 1, instant: true, streams: <SourceStream>[fakeStream('a1')]);
    final FakeSource b = FakeSource('b', priority: 2, instant: true, streams: <SourceStream>[fakeStream('b1')]);
    final SourceSession session = SourceSession(
      media: demoMedia,
      providers: <SourceProvider>[a, b],
      onSourceConfirmed: confirmed.add,
      onSourceFailed: failed.add,
    );
    addTearDown(session.dispose);
    await session.autoStart();
    expect(confirmed, isEmpty);

    session.confirmCurrent();
    session.confirmCurrent();
    expect(confirmed, <String>['a']);

    await session.select('b');
    expect(confirmed, <String>['a', 'b']);

    await session.reportFailure();
    expect(failed, <String>['b']);
  });

  test('a source that only opens a website is never opened by itself or remembered', () async {
    final List<String> confirmed = <String>[];
    final FakeSource site = FakeSource(
      'site',
      priority: 1,
      instant: true,
      manualOnly: true,
      streams: <SourceStream>[fakeStream('s1')],
    );
    final FakeSource player = FakeSource(
      'player',
      priority: 9,
      instant: true,
      streams: <SourceStream>[fakeStream('p1')],
    );
    final SourceSession session = SourceSession(
      media: demoMedia,
      providers: <SourceProvider>[site, player],
      onSourceConfirmed: confirmed.add,
    );
    addTearDown(session.dispose);

    await session.autoStart();
    expect(session.currentId, 'player');

    await session.select('site');
    expect(session.currentId, 'site');
    session.confirmCurrent();
    expect(confirmed, isEmpty);
  });

  test('SUB and DUB streams of one source can be switched', () async {
    final FakeSource source = FakeSource(
      'a',
      priority: 1,
      instant: true,
      streams: const <SourceStream>[
        SourceStream(label: 'Sub', url: 'https://x/sub', isEmbed: true, audio: 'sub'),
        SourceStream(label: 'Dub', url: 'https://x/dub', isEmbed: true, audio: 'dub'),
      ],
    );
    final SourceSession session = SourceSession(media: demoMedia, providers: <SourceProvider>[source]);
    addTearDown(session.dispose);
    await session.autoStart();

    expect(session.currentAudio, 'sub');

    session.selectAudio('dub');
    expect(session.currentAudio, 'dub');
    expect(session.currentStream?.url, 'https://x/dub');
  });

  test('the chosen audio is kept when another source is picked', () async {
    SourceStream sub(String url) => SourceStream(label: 'Sub', url: url, audio: 'sub');
    SourceStream dub(String url) => SourceStream(label: 'Dub', url: url, audio: 'dub');
    final FakeSource a = FakeSource('a', priority: 1, instant: true, streams: <SourceStream>[sub('https://a/sub'), dub('https://a/dub')]);
    final FakeSource b = FakeSource('b', priority: 2, instant: true, streams: <SourceStream>[sub('https://b/sub'), dub('https://b/dub')]);
    final SourceSession session = SourceSession(media: demoMedia, providers: <SourceProvider>[a, b]);
    addTearDown(session.dispose);
    await session.autoStart();
    session.selectAudio('dub');

    await session.select('b');

    expect(session.currentStream?.url, 'https://b/dub');
  });
}
