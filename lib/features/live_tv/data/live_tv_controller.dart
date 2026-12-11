import 'dart:async';
import 'dart:convert';

import 'package:anisere/features/live_tv/data/live_json_parser.dart';
import 'package:anisere/features/live_tv/data/live_probe.dart';
import 'package:anisere/features/live_tv/data/m3u_parser.dart';
import 'package:anisere/features/live_tv/domain/live_channel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// How a source's list is written.
enum LiveSourceKind { m3u, json }

/// One list of channels the user can choose in Live TV ("Source 1", "Source 2"...). Every source
/// has its own channels and categories. To add a source, add an entry to [liveSources].
class LiveSourceDef {
  const LiveSourceDef({
    required this.id,
    required this.name,
    required this.kind,
    required this.urls,
    this.defaultGroup = 'Other',
    this.githubRepo,
    this.seedAsset,
  });

  final String id;
  final String name;
  final LiveSourceKind kind;

  /// Where the list is downloaded from, tried in order.
  final List<String> urls;

  /// The category of channels that do not have one.
  final String defaultGroup;

  /// `owner/repo` of a GitHub repository to look in when the addresses stop working: the first
  /// `.json` file that looks like a live TV list is used. This follows a file that is renamed.
  final String? githubRepo;

  /// A copy shipped with the app, used when nothing can be downloaded.
  final String? seedAsset;
}

/// The sources, in the order of the buttons. They are downloaded again regularly, so new and
/// fixed channels arrive without an app update.
const List<LiveSourceDef> liveSources = <LiveSourceDef>[
  LiveSourceDef(
    id: 's1',
    name: 'Source 1',
    kind: LiveSourceKind.m3u,
    urls: <String>[
      // The open-source repository abusaeeidx/Mrgify-BDIX-IPTV, updated every few minutes.
      'https://raw.githubusercontent.com/abusaeeidx/Mrgify-BDIX-IPTV/main/playlist.m3u',
    ],
    defaultGroup: 'Bangladesh',
  ),
  LiveSourceDef(
    id: 's2',
    name: 'Source 2',
    kind: LiveSourceKind.json,
    urls: <String>[
      // The repository priofytv/Priofy-Data.
      'https://raw.githubusercontent.com/priofytv/Priofy-Data/main/live_tv.json',
    ],
    githubRepo: 'priofytv/Priofy-Data',
    seedAsset: 'assets/live_tv_seed.json',
  ),
  LiveSourceDef(
    id: 's3',
    name: 'Source 3',
    kind: LiveSourceKind.m3u,
    urls: <String>[
      'https://iptv-org.github.io/iptv/countries/bd.m3u',
      'https://iptv-org.github.io/iptv/categories/sports.m3u',
    ],
    defaultGroup: 'Bangladesh',
  ),
];

/// What one source shows: only channels whose stream answered the last check.
@immutable
class LiveSourceState {
  const LiveSourceState({
    this.channels = const <LiveChannel>[],
    this.total = 0,
    this.checked = 0,
    this.syncing = false,
    this.lastSync,
    this.error,
  });

  final List<LiveChannel> channels;

  /// Channels to check in the current sync and how many are done.
  final int total;
  final int checked;
  final bool syncing;
  final DateTime? lastSync;
  final String? error;

  LiveSourceState copyWith({
    List<LiveChannel>? channels,
    int? total,
    int? checked,
    bool? syncing,
    DateTime? lastSync,
    String? error,
    bool clearError = false,
  }) {
    return LiveSourceState(
      channels: channels ?? this.channels,
      total: total ?? this.total,
      checked: checked ?? this.checked,
      syncing: syncing ?? this.syncing,
      lastSync: lastSync ?? this.lastSync,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

@immutable
class LiveTvState {
  const LiveTvState({
    this.selected = 's1',
    this.sources = const <String, LiveSourceState>{},
    this.favorites = const <String>{},
    this.recents = const <String>[],
  });

  /// The id of the source chosen in the Live TV screen.
  final String selected;
  final Map<String, LiveSourceState> sources;
  final Set<String> favorites;
  final List<String> recents;

  LiveSourceState stateOf(String id) => sources[id] ?? const LiveSourceState();

  /// The state of the chosen source.
  LiveSourceState get current => stateOf(selected);

  LiveSourceDef get selectedDef =>
      liveSources.firstWhere((LiveSourceDef s) => s.id == selected, orElse: () => liveSources.first);

  LiveTvState copyWith({
    String? selected,
    Map<String, LiveSourceState>? sources,
    Set<String>? favorites,
    List<String>? recents,
  }) {
    return LiveTvState(
      selected: selected ?? this.selected,
      sources: sources ?? this.sources,
      favorites: favorites ?? this.favorites,
      recents: recents ?? this.recents,
    );
  }
}

/// The checking work of one source (kept between syncs so checked links are not checked again
/// at once).
class _SourceWork {
  Map<String, int> aliveAt = <String, int>{};
  Map<String, int> deadAt = <String, int>{};
  final Map<String, LiveChannel> found = <String, LiveChannel>{};
  List<String> order = <String>[];
  bool running = false;
}

/// Downloads the chosen source in the background, checks which channels really work, keeps only
/// those, and repeats every [syncEvery]. Other sources are loaded when the user opens them.
class LiveTvController extends Notifier<LiveTvState> {
  static const Duration syncEvery = Duration(minutes: 20);
  static const Duration _aliveTtl = Duration(minutes: 12);
  static const Duration _deadTtl = Duration(minutes: 45);
  static const String _selectedKey = 'live_tv_source_v3';
  static const String _favoritesKey = 'live_tv_favorites_v2';
  static const String _recentKey = 'live_tv_recent_v2';

  final http.Client _client = http.Client();
  final Map<String, _SourceWork> _work = <String, _SourceWork>{};
  Timer? _timer;
  Timer? _publishTimer;
  bool _disposed = false;

  _SourceWork _workOf(String id) => _work.putIfAbsent(id, _SourceWork.new);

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
    await _loadPrefs();
    if (_disposed) {
      return;
    }
    for (final LiveSourceDef source in liveSources) {
      await _loadCache(source.id);
    }
    if (_disposed) {
      return;
    }
    unawaited(refresh(state.selected));
    _timer = Timer.periodic(syncEvery, (Timer timer) => unawaited(refresh(state.selected)));
  }

  Future<void> _loadPrefs() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String saved = prefs.getString(_selectedKey) ?? liveSources.first.id;
      state = state.copyWith(
        selected: liveSources.any((LiveSourceDef s) => s.id == saved) ? saved : liveSources.first.id,
        favorites: (prefs.getStringList(_favoritesKey) ?? <String>[]).toSet(),
        recents: prefs.getStringList(_recentKey) ?? <String>[],
      );
    } catch (error) {
      debugPrint('Live TV settings not loaded: $error');
    }
  }

  Future<void> _loadCache(String id) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? aliveJson = prefs.getString('live_tv_alive_v3_$id');
      final List<LiveChannel> cached = <LiveChannel>[];
      if (aliveJson != null) {
        for (final dynamic item in jsonDecode(aliveJson) as List<dynamic>) {
          cached.add(LiveChannel.fromJson(item as Map<String, dynamic>));
        }
      }
      final _SourceWork work = _workOf(id);
      final String? timesJson = prefs.getString('live_tv_times_v3_$id');
      if (timesJson != null) {
        final Map<String, dynamic> times = jsonDecode(timesJson) as Map<String, dynamic>;
        work.aliveAt = _intMap(times['alive']);
        work.deadAt = _intMap(times['dead']);
      }
      for (final LiveChannel channel in cached) {
        work.found[channel.id] = channel;
      }
      work.order = cached.map((LiveChannel c) => c.id).toList();
      if (!_disposed && cached.isNotEmpty) {
        _setSource(id, state.stateOf(id).copyWith(channels: cached));
      }
    } catch (error) {
      debugPrint('Live TV cache of $id not loaded: $error');
    }
  }

  Map<String, int> _intMap(dynamic raw) {
    if (raw is! Map<String, dynamic>) {
      return <String, int>{};
    }
    return raw.map((String key, dynamic value) => MapEntry<String, int>(key, (value as num).toInt()));
  }

  void _setSource(String id, LiveSourceState value) {
    if (_disposed) {
      return;
    }
    state = state.copyWith(sources: <String, LiveSourceState>{...state.sources, id: value});
  }

  /// The user chose a source. It is checked now when it has not been checked recently.
  Future<void> select(String id) async {
    if (!liveSources.any((LiveSourceDef s) => s.id == id)) {
      return;
    }
    state = state.copyWith(selected: id);
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_selectedKey, id);
    } catch (error) {
      debugPrint('Source choice not saved: $error');
    }
    final DateTime? last = state.stateOf(id).lastSync;
    if (last == null || DateTime.now().difference(last) > const Duration(minutes: 10)) {
      unawaited(refresh(id));
    }
  }

  /// Downloads source [id] and checks its channels now (also the refresh button).
  Future<void> refresh([String? id]) async {
    final String sourceId = id ?? state.selected;
    final LiveSourceDef def = liveSources.firstWhere(
      (LiveSourceDef s) => s.id == sourceId,
      orElse: () => liveSources.first,
    );
    final _SourceWork work = _workOf(def.id);
    if (work.running || _disposed) {
      return;
    }
    work.running = true;
    _setSource(def.id, state.stateOf(def.id).copyWith(syncing: true, checked: 0, total: 0, clearError: true));
    try {
      final List<LiveChannel> candidates = await _download(def);
      if (candidates.isEmpty) {
        _setSource(
          def.id,
          state.stateOf(def.id).copyWith(syncing: false, error: 'Could not download this source.'),
        );
        return;
      }
      final Map<String, List<LiveChannel>> groups = <String, List<LiveChannel>>{};
      for (final LiveChannel channel in candidates) {
        groups.putIfAbsent(channel.id, () => <LiveChannel>[]).add(channel);
      }
      work.order = groups.keys.toList();
      _setSource(def.id, state.stateOf(def.id).copyWith(total: groups.length));
      int next = 0;
      int done = 0;
      final List<List<LiveChannel>> list = groups.values.toList();
      Future<void> worker() async {
        while (!_disposed && next < list.length) {
          final List<LiveChannel> group = list[next++];
          await _resolveGroup(work, group);
          done++;
          _schedulePublish(def.id, done);
        }
      }

      await Future.wait(<Future<void>>[for (int i = 0; i < 6; i++) worker()]);
      if (_disposed) {
        return;
      }
      // Drop channels that left the list.
      work.found.removeWhere((String key, LiveChannel c) => !groups.containsKey(key));
      _publish(def.id, done);
      await _saveCache(def.id, candidates);
      _setSource(def.id, state.stateOf(def.id).copyWith(syncing: false, lastSync: DateTime.now()));
    } catch (error) {
      debugPrint('Live TV sync of ${def.id} failed: $error');
      _setSource(def.id, state.stateOf(def.id).copyWith(syncing: false, error: 'Sync failed.'));
    } finally {
      work.running = false;
    }
  }

  /// The channels of a source: downloaded, else found in its GitHub repository, else the copy
  /// shipped with the app.
  Future<List<LiveChannel>> _download(LiveSourceDef def) async {
    final List<LiveChannel> all = <LiveChannel>[];
    final Set<String> seen = <String>{};

    void add(List<LiveChannel> channels) {
      for (final LiveChannel channel in channels) {
        if (seen.add(channel.url)) {
          all.add(channel);
        }
      }
    }

    for (final String url in def.urls) {
      add(await _fetchList(def, url));
    }
    if (all.isEmpty && def.githubRepo != null) {
      final String? found = await _findInRepo(def.githubRepo!);
      if (found != null) {
        add(await _fetchList(def, found));
      }
    }
    if (all.isEmpty && def.seedAsset != null) {
      try {
        add(_parse(def, await rootBundle.loadString(def.seedAsset!)));
      } catch (error) {
        debugPrint('Seed list of ${def.id} not read: $error');
      }
    }
    return all;
  }

  List<LiveChannel> _parse(LiveSourceDef def, String body) {
    return def.kind == LiveSourceKind.json
        ? parseLiveJson(body, defaultGroup: def.defaultGroup)
        : parseM3u(body, defaultGroup: def.defaultGroup);
  }

  Future<List<LiveChannel>> _fetchList(LiveSourceDef def, String url) async {
    try {
      final http.Response response =
          await _client.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        return const <LiveChannel>[];
      }
      return _parse(def, utf8.decode(response.bodyBytes, allowMalformed: true));
    } catch (error) {
      debugPrint('List $url not loaded: $error');
      return const <LiveChannel>[];
    }
  }

  /// Looks in a GitHub repository for the live TV `.json` file (the repository can rename or
  /// move it) and returns its download address.
  Future<String?> _findInRepo(String repo) async {
    try {
      final http.Response response = await _client
          .get(Uri.parse('https://api.github.com/repos/$repo/contents/'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        return null;
      }
      final List<dynamic> files = jsonDecode(response.body) as List<dynamic>;
      String? best;
      int bestRank = 99;
      for (final dynamic file in files) {
        if (file is! Map<String, dynamic>) {
          continue;
        }
        final String name = ('${file['name']}').toLowerCase();
        final String? download = file['download_url'] as String?;
        if (download == null || !name.endsWith('.json')) {
          continue;
        }
        final int rank = name == 'live_tv.json'
            ? 0
            : name.contains('live')
                ? 1
                : name.contains('tv')
                    ? 2
                    : 99;
        if (rank < bestRank) {
          bestRank = rank;
          best = download;
        }
      }
      return best;
    } catch (error) {
      debugPrint('Repository $repo not read: $error');
      return null;
    }
  }

  /// Finds the first working link of one channel, trying the links in list order.
  Future<void> _resolveGroup(_SourceWork work, List<LiveChannel> candidates) async {
    for (final LiveChannel channel in candidates) {
      final int now = DateTime.now().millisecondsSinceEpoch;
      final int? aliveAt = work.aliveAt[channel.url];
      final int? deadAt = work.deadAt[channel.url];
      bool alive;
      if (aliveAt != null && now - aliveAt < _aliveTtl.inMilliseconds) {
        alive = true;
      } else if (deadAt != null && now - deadAt < _deadTtl.inMilliseconds) {
        alive = false;
      } else {
        alive = await probeChannel(_client, channel);
        if (alive) {
          work.aliveAt[channel.url] = now;
          work.deadAt.remove(channel.url);
        } else {
          work.deadAt[channel.url] = now;
          work.aliveAt.remove(channel.url);
        }
      }
      if (_disposed) {
        return;
      }
      if (alive) {
        work.found[channel.id] = channel;
        return;
      }
    }
    work.found.remove(candidates.first.id);
  }

  void _schedulePublish(String id, int done) {
    if (_publishTimer?.isActive ?? false) {
      return;
    }
    _publishTimer = Timer(const Duration(milliseconds: 700), () => _publish(id, done));
  }

  void _publish(String id, int done) {
    if (_disposed) {
      return;
    }
    final _SourceWork work = _workOf(id);
    final List<LiveChannel> channels = <LiveChannel>[
      for (final String key in work.order)
        if (work.found.containsKey(key)) work.found[key]!,
    ];
    _setSource(id, state.stateOf(id).copyWith(channels: channels, checked: done));
  }

  Future<void> _saveCache(String id, List<LiveChannel> candidates) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final _SourceWork work = _workOf(id);
      final Set<String> urls = candidates.map((LiveChannel c) => c.url).toSet();
      work.aliveAt.removeWhere((String url, int at) => !urls.contains(url));
      work.deadAt.removeWhere((String url, int at) => !urls.contains(url));
      await prefs.setString(
        'live_tv_alive_v3_$id',
        jsonEncode(state.stateOf(id).channels.map((LiveChannel c) => c.toJson()).toList()),
      );
      await prefs.setString(
        'live_tv_times_v3_$id',
        jsonEncode(<String, dynamic>{'alive': work.aliveAt, 'dead': work.deadAt}),
      );
    } catch (error) {
      debugPrint('Live TV cache of $id not saved: $error');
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

/// The category chip a channel belongs to, for lists whose categories are not clean (M3U lists
/// with free-form `group-title` names). JSON lists already have clean categories.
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

/// The category of [channel] as the chips of source [def] show it.
String liveCategoryFor(LiveSourceDef def, LiveChannel channel) {
  return def.kind == LiveSourceKind.json ? (channel.group ?? 'Other') : liveCategoryOf(channel);
}

/// Whether the sync starts when the app starts. Tests turn it off.
final Provider<bool> liveTvAutoStartProvider = Provider<bool>((Ref ref) => true);
