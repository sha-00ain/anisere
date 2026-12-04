import 'dart:async';
import 'dart:convert';

import 'package:anisere/features/live_tv/data/live_probe.dart';
import 'package:anisere/features/live_tv/data/m3u_parser.dart';
import 'package:anisere/features/live_tv/domain/live_channel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// A playlist that is downloaded again and again, so new and fixed channels arrive by themselves.
class LiveSource {
  const LiveSource(this.url, this.defaultGroup);

  final String url;
  final String defaultGroup;
}

/// The playlists in use. The first one is the open-source repository
/// `abusaeeidx/Mrgify-BDIX-IPTV`, which its author updates every few minutes.
const List<LiveSource> liveSources = <LiveSource>[
  LiveSource(
    'https://raw.githubusercontent.com/abusaeeidx/Mrgify-BDIX-IPTV/main/playlist.m3u',
    'Bangladesh',
  ),
  LiveSource('https://iptv-org.github.io/iptv/countries/bd.m3u', 'Bangladesh'),
  LiveSource('https://iptv-org.github.io/iptv/categories/sports.m3u', 'Sports'),
];

/// What the Live TV screen shows: only channels whose stream answered.
@immutable
class LiveTvState {
  const LiveTvState({
    this.channels = const <LiveChannel>[],
    this.favorites = const <String>{},
    this.recents = const <String>[],
    this.total = 0,
    this.checked = 0,
    this.syncing = false,
    this.lastSync,
    this.error,
  });

  final List<LiveChannel> channels;
  final Set<String> favorites;
  final List<String> recents;

  /// Channels to check in the current sync and how many are done.
  final int total;
  final int checked;
  final bool syncing;
  final DateTime? lastSync;
  final String? error;

  LiveTvState copyWith({
    List<LiveChannel>? channels,
    Set<String>? favorites,
    List<String>? recents,
    int? total,
    int? checked,
    bool? syncing,
    DateTime? lastSync,
    String? error,
    bool clearError = false,
  }) {
    return LiveTvState(
      channels: channels ?? this.channels,
      favorites: favorites ?? this.favorites,
      recents: recents ?? this.recents,
      total: total ?? this.total,
      checked: checked ?? this.checked,
      syncing: syncing ?? this.syncing,
      lastSync: lastSync ?? this.lastSync,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Downloads the playlists in the background, checks which channels really work, keeps only
/// those, and repeats every [syncEvery].
class LiveTvController extends Notifier<LiveTvState> {
  static const Duration syncEvery = Duration(minutes: 20);
  static const Duration _aliveTtl = Duration(minutes: 12);
  static const Duration _deadTtl = Duration(minutes: 45);
  static const String _aliveKey = 'live_tv_alive_v2';
  static const String _timesKey = 'live_tv_times_v2';
  static const String _favoritesKey = 'live_tv_favorites_v2';
  static const String _recentKey = 'live_tv_recent_v2';

  final http.Client _client = http.Client();
  Timer? _timer;
  Timer? _publishTimer;
  bool _running = false;
  bool _disposed = false;
  Map<String, int> _aliveAt = <String, int>{};
  Map<String, int> _deadAt = <String, int>{};
  final Map<String, LiveChannel> _found = <String, LiveChannel>{};
  List<String> _order = <String>[];

  @override
  LiveTvState build() {
    ref.onDispose(() {
      _disposed = true;
      _timer?.cancel();
      _publishTimer?.cancel();
      _client.close();
    });
    Future<void>.microtask(_start);
    return const LiveTvState();
  }

  Future<void> _start() async {
    await _loadCache();
    if (_disposed) {
      return;
    }
    unawaited(refresh());
    _timer = Timer.periodic(syncEvery, (Timer timer) => unawaited(refresh()));
  }

  Future<void> _loadCache() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? aliveJson = prefs.getString(_aliveKey);
      final List<LiveChannel> cached = <LiveChannel>[];
      if (aliveJson != null) {
        for (final dynamic item in jsonDecode(aliveJson) as List<dynamic>) {
          cached.add(LiveChannel.fromJson(item as Map<String, dynamic>));
        }
      }
      final String? timesJson = prefs.getString(_timesKey);
      if (timesJson != null) {
        final Map<String, dynamic> times = jsonDecode(timesJson) as Map<String, dynamic>;
        _aliveAt = _intMap(times['alive']);
        _deadAt = _intMap(times['dead']);
      }
      for (final LiveChannel channel in cached) {
        _found[channel.id] = channel;
      }
      _order = cached.map((LiveChannel c) => c.id).toList();
      if (_disposed) {
        return;
      }
      state = state.copyWith(
        channels: cached,
        favorites: (prefs.getStringList(_favoritesKey) ?? <String>[]).toSet(),
        recents: prefs.getStringList(_recentKey) ?? <String>[],
      );
    } catch (error) {
      debugPrint('Live TV cache not loaded: $error');
    }
  }

  Map<String, int> _intMap(dynamic raw) {
    if (raw is! Map<String, dynamic>) {
      return <String, int>{};
    }
    return raw.map((String key, dynamic value) => MapEntry<String, int>(key, (value as num).toInt()));
  }

  /// Downloads the playlists and checks the channels now (also called by the refresh button).
  Future<void> refresh() async {
    if (_running || _disposed) {
      return;
    }
    _running = true;
    state = state.copyWith(syncing: true, checked: 0, total: 0, clearError: true);
    try {
      final List<LiveChannel> candidates = await _download();
      if (candidates.isEmpty) {
        state = state.copyWith(syncing: false, error: 'Could not download the channel lists.');
        return;
      }
      final Map<String, List<LiveChannel>> groups = <String, List<LiveChannel>>{};
      for (final LiveChannel channel in candidates) {
        groups.putIfAbsent(channel.id, () => <LiveChannel>[]).add(channel);
      }
      _order = groups.keys.toList();
      state = state.copyWith(total: groups.length);
      int next = 0;
      int done = 0;
      final List<List<LiveChannel>> list = groups.values.toList();
      Future<void> worker() async {
        while (!_disposed && next < list.length) {
          final List<LiveChannel> group = list[next++];
          await _resolveGroup(group);
          done++;
          _schedulePublish(done);
        }
      }

      await Future.wait(<Future<void>>[for (int i = 0; i < 10; i++) worker()]);
      if (_disposed) {
        return;
      }
      // Drop channels that left the playlists.
      _found.removeWhere((String id, LiveChannel c) => !groups.containsKey(id));
      _publish(done);
      await _saveCache(candidates);
      state = state.copyWith(syncing: false, lastSync: DateTime.now());
    } catch (error) {
      debugPrint('Live TV sync failed: $error');
      if (!_disposed) {
        state = state.copyWith(syncing: false, error: 'Sync failed.');
      }
    } finally {
      _running = false;
    }
  }

  Future<List<LiveChannel>> _download() async {
    final List<LiveChannel> all = <LiveChannel>[];
    final Set<String> seen = <String>{};
    for (final LiveSource source in liveSources) {
      try {
        final http.Response response =
            await _client.get(Uri.parse(source.url)).timeout(const Duration(seconds: 20));
        if (response.statusCode != 200) {
          continue;
        }
        final String body = utf8.decode(response.bodyBytes, allowMalformed: true);
        for (final LiveChannel channel in parseM3u(body, defaultGroup: source.defaultGroup)) {
          if (seen.add(channel.url)) {
            all.add(channel);
          }
        }
      } catch (error) {
        debugPrint('Playlist ${source.url} not loaded: $error');
      }
    }
    return all;
  }

  /// Finds the first working link of one channel, trying the links in playlist order.
  Future<void> _resolveGroup(List<LiveChannel> candidates) async {
    for (final LiveChannel channel in candidates) {
      final int now = DateTime.now().millisecondsSinceEpoch;
      final int? aliveAt = _aliveAt[channel.url];
      final int? deadAt = _deadAt[channel.url];
      bool alive;
      if (aliveAt != null && now - aliveAt < _aliveTtl.inMilliseconds) {
        alive = true;
      } else if (deadAt != null && now - deadAt < _deadTtl.inMilliseconds) {
        alive = false;
      } else {
        alive = await probeChannel(_client, channel);
        if (alive) {
          _aliveAt[channel.url] = now;
          _deadAt.remove(channel.url);
        } else {
          _deadAt[channel.url] = now;
          _aliveAt.remove(channel.url);
        }
      }
      if (_disposed) {
        return;
      }
      if (alive) {
        _found[channel.id] = channel;
        return;
      }
    }
    _found.remove(candidates.first.id);
  }

  void _schedulePublish(int done) {
    if (_publishTimer?.isActive ?? false) {
      return;
    }
    _publishTimer = Timer(const Duration(milliseconds: 700), () => _publish(done));
  }

  void _publish(int done) {
    if (_disposed) {
      return;
    }
    final List<LiveChannel> channels = <LiveChannel>[
      for (final String id in _order)
        if (_found.containsKey(id)) _found[id]!,
    ];
    state = state.copyWith(channels: channels, checked: done);
  }

  Future<void> _saveCache(List<LiveChannel> candidates) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final Set<String> urls = candidates.map((LiveChannel c) => c.url).toSet();
      _aliveAt.removeWhere((String url, int at) => !urls.contains(url));
      _deadAt.removeWhere((String url, int at) => !urls.contains(url));
      await prefs.setString(
        _aliveKey,
        jsonEncode(state.channels.map((LiveChannel c) => c.toJson()).toList()),
      );
      await prefs.setString(
        _timesKey,
        jsonEncode(<String, dynamic>{'alive': _aliveAt, 'dead': _deadAt}),
      );
    } catch (error) {
      debugPrint('Live TV cache not saved: $error');
    }
  }

  Future<void> toggleFavorite(String id) async {
    final Set<String> favorites = Set<String>.of(state.favorites);
    if (!favorites.remove(id)) {
      favorites.add(id);
    }
    state = state.copyWith(favorites: favorites);
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_favoritesKey, favorites.toList());
    } catch (error) {
      debugPrint('Favorites not saved: $error');
    }
  }

  Future<void> addRecent(String id) async {
    final List<String> recents = <String>[id, ...state.recents.where((String r) => r != id)]
        .take(20)
        .toList();
    state = state.copyWith(recents: recents);
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentKey, recents);
    } catch (error) {
      debugPrint('Recents not saved: $error');
    }
  }
}

final NotifierProvider<LiveTvController, LiveTvState> liveTvControllerProvider =
    NotifierProvider<LiveTvController, LiveTvState>(LiveTvController.new);

/// The category chip a channel belongs to.
String liveCategoryOf(LiveChannel channel) {
  final String group = (channel.group ?? '').toLowerCase();
  if (channel.isSports || group.contains('football') || group.contains('cricket')) {
    return 'Sports';
  }
  if (group.contains('bdix')) {
    return 'BDIX';
  }
  if (group.contains('bangla') || group == 'bangladesh') {
    return 'Bangla';
  }
  if (group.contains('news')) {
    return 'News';
  }
  if (group.contains('kid')) {
    return 'Kids';
  }
  if (group.contains('music')) {
    return 'Music';
  }
  if (group.contains('radio')) {
    return 'Radio';
  }
  if (group.contains('relig')) {
    return 'Religious';
  }
  if (group.contains('hindi') || group == 'india') {
    return 'Hindi';
  }
  if (group.contains('english')) {
    return 'English';
  }
  if (group.contains('urd')) {
    return 'Urdu';
  }
  return 'Other';
}

/// Whether the sync starts when the app starts. Tests turn it off.
final Provider<bool> liveTvAutoStartProvider = Provider<bool>((Ref ref) => true);
