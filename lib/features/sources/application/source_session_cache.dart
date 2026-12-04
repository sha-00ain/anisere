import 'dart:async';

import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/player/application/embed_page_host.dart';
import 'package:anisere/features/player/application/windows_web_host.dart';
import 'package:anisere/features/sources/application/source_providers.dart';
import 'package:anisere/features/sources/application/source_session.dart';
import 'package:anisere/features/sources/data/primary_source_store.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps a few [SourceSession]s alive, and starts one BEFORE the user presses Watch.
///
/// When a title's details open, its session is created and started in the background: the
/// primary (last working) source is chosen, and its player page starts loading. Pressing Watch
/// then shows a player that is already (almost) ready instead of a "searching" screen. The other
/// sources keep being checked in the background and are one tap away.
class SourceSessionCache {
  SourceSessionCache(this._ref);

  static const int _maxSessions = 4;

  final Ref _ref;
  final Map<String, SourceSession> _sessions = <String, SourceSession>{};
  final Map<String, Future<SourceSession>> _pending = <String, Future<SourceSession>>{};
  final Map<String, int> _users = <String, int>{};

  /// A key that tells titles and episodes apart.
  static String keyOf(MediaModel media) =>
      '${media.uid}:${media.seasonNumber}:${media.episodeNumber}';

  /// Starts [media]'s session in the background (the details screen calls this).
  void prewarm(MediaModel media) {
    obtain(media).then<void>(
      (SourceSession session) {},
      onError: (Object error) => debugPrint('Prewarm failed: $error'),
    );
  }

  /// The session of [media], created and started if it does not exist yet.
  Future<SourceSession> obtain(MediaModel media) {
    final String key = keyOf(media);
    final SourceSession? existing = _sessions[key];
    if (existing != null) {
      // Most recently used goes last.
      _sessions.remove(key);
      _sessions[key] = existing;
      return Future<SourceSession>.value(existing);
    }
    return _pending.putIfAbsent(key, () => _create(key, media));
  }

  /// A screen is using the session of [media]: it is not thrown away meanwhile.
  Future<SourceSession> acquire(MediaModel media) async {
    final String key = keyOf(media);
    _users[key] = (_users[key] ?? 0) + 1;
    try {
      return await obtain(media);
    } catch (_) {
      release(media);
      rethrow;
    }
  }

  void release(MediaModel media) {
    final String key = keyOf(media);
    final int users = (_users[key] ?? 1) - 1;
    if (users <= 0) {
      _users.remove(key);
    } else {
      _users[key] = users;
    }
    _evict();
  }

  Future<SourceSession> _create(String key, MediaModel media) async {
    try {
      final List<SourceProvider> providers = await _ref.read(sourceProvidersProvider.future);
      final PrimarySourceStore store = _ref.read(primarySourceStoreProvider);
      final String? preferred = await store.read();
      final SourceSession session = SourceSession(
        media: media,
        providers: providers,
        preferredId: preferred,
        onSourceConfirmed: (String id) => unawaited(store.write(id)),
        onSourceFailed: (String id) => unawaited(store.clearIf(id)),
      );
      _sessions[key] = session;
      _evict();
      unawaited(_start(session));
      return session;
    } finally {
      _pending.remove(key);
    }
  }

  /// Starts the session and begins loading the page of the source it chose.
  Future<void> _start(SourceSession session) async {
    await session.autoStart();
    final SourceStream? stream = session.currentStream;
    if (stream != null && stream.isEmbed) {
      if (defaultTargetPlatform == TargetPlatform.windows) {
        unawaited(WindowsWebHost.instance.preload(stream.url));
      } else {
        EmbedPageCache.instance.preload(stream.url);
      }
    }
  }

  void _evict() {
    while (_sessions.length > _maxSessions) {
      String? victim;
      for (final String key in _sessions.keys) {
        if ((_users[key] ?? 0) == 0) {
          victim = key;
          break;
        }
      }
      if (victim == null) {
        return;
      }
      _sessions.remove(victim)?.dispose();
    }
  }

  void disposeAll() {
    for (final SourceSession session in _sessions.values) {
      session.dispose();
    }
    _sessions.clear();
  }
}

final Provider<SourceSessionCache> sourceSessionCacheProvider = Provider<SourceSessionCache>((Ref ref) {
  final SourceSessionCache cache = SourceSessionCache(ref);
  ref.onDispose(cache.disposeAll);
  return cache;
});
