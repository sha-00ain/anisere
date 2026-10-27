import 'dart:async';

import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter/foundation.dart';

/// Keeps track of every source for one title: which are ready, which failed, which one is
/// playing. Tries sources by priority, switches when one fails or times out, and lets the user
/// switch by hand.
class SourceSession extends ChangeNotifier {
  SourceSession({required this.media, required List<SourceProvider> providers})
      : providers = (providers.where((SourceProvider p) => p.supports(media)).toList()
          ..sort((SourceProvider a, SourceProvider b) => a.priority.compareTo(b.priority)));

  final MediaModel media;

  /// Sources that can have this title, best priority first.
  final List<SourceProvider> providers;

  final Map<String, SourceStatus> _status = <String, SourceStatus>{};
  final Map<String, List<SourceStream>> _streams = <String, List<SourceStream>>{};
  final Map<String, String> _errors = <String, String>{};
  final Map<String, Future<void>> _inflight = <String, Future<void>>{};
  final Map<String, Set<int>> _failedStreams = <String, Set<int>>{};
  String? _currentId;
  String? _wantedId;
  int _streamIndex = 0;
  bool _advancing = false;
  bool _disposed = false;

  String? get currentId => _currentId;

  int get streamIndex => _streamIndex;

  SourceStatus statusOf(String id) => _status[id] ?? SourceStatus.idle;

  String? errorOf(String id) => _errors[id];

  List<SourceStream> streamsOf(String id) => _streams[id] ?? const <SourceStream>[];

  /// The stream that should be playing now, or null before any source worked.
  SourceStream? get currentStream {
    final String? id = _currentId;
    if (id == null) {
      return null;
    }
    final List<SourceStream> list = streamsOf(id);
    if (_streamIndex < 0 || _streamIndex >= list.length) {
      return null;
    }
    return list[_streamIndex];
  }

  bool get isSearching => _status.values.any((SourceStatus s) => s == SourceStatus.resolving);

  /// True when every source was tried and none worked.
  bool get allFailed {
    return providers.isNotEmpty &&
        providers.every((SourceProvider p) => statusOf(p.id) == SourceStatus.failed);
  }

  SourceProvider? _byId(String id) {
    for (final SourceProvider provider in providers) {
      if (provider.id == id) {
        return provider;
      }
    }
    return null;
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _setCurrent(String id, int index) {
    _wantedId = id;
    _currentId = id;
    _streamIndex = index;
    _notify();
  }

  /// Tries the sources one after the other, best priority first, and plays the first that works.
  Future<void> autoStart() async {
    for (final SourceProvider provider in providers) {
      if (_disposed || _wantedId != null) {
        return;
      }
      await _resolve(provider);
      if (_disposed) {
        return;
      }
      if (_wantedId == null && statusOf(provider.id) == SourceStatus.ready) {
        _setCurrent(provider.id, 0);
        return;
      }
    }
    _notify();
  }

  /// The user picked a source. A failed source is tried again.
  Future<void> select(String id) async {
    final SourceProvider? provider = _byId(id);
    if (provider == null) {
      return;
    }
    _wantedId = id;
    if (statusOf(id) != SourceStatus.ready) {
      await _resolve(provider);
    }
    if (_disposed || _wantedId != id) {
      return;
    }
    if (statusOf(id) == SourceStatus.ready) {
      _setCurrent(id, 0);
    }
  }

  /// The user picked another file or episode of the current source.
  void selectStream(int index) {
    final String? id = _currentId;
    if (id == null || index < 0 || index >= streamsOf(id).length) {
      return;
    }
    _streamIndex = index;
    _notify();
  }

  /// Index of another stream of the same video (a mirror) that has not failed yet, or null.
  /// Also remembers that the current stream failed.
  int? _nextMirror(String id) {
    final List<SourceStream> list = streamsOf(id);
    if (_streamIndex < 0 || _streamIndex >= list.length) {
      return null;
    }
    final Set<int> failed = _failedStreams.putIfAbsent(id, () => <int>{})..add(_streamIndex);
    final String? group = list[_streamIndex].group;
    if (group == null) {
      return null;
    }
    for (int i = 0; i < list.length; i++) {
      if (list[i].group == group && !failed.contains(i)) {
        return i;
      }
    }
    return null;
  }

  /// The current stream could not play. Tries a mirror of the same video first (for example the
  /// same file on another server), then marks the source failed and moves to the next source.
  Future<void> reportFailure() async {
    final String? failedId = _currentId;
    if (failedId == null || _advancing) {
      return;
    }
    final int? mirror = _nextMirror(failedId);
    if (mirror != null) {
      _streamIndex = mirror;
      _notify();
      return;
    }
    _advancing = true;
    try {
      _status[failedId] = SourceStatus.failed;
      _errors[failedId] = 'Playback failed';
      _notify();
      for (final SourceProvider provider in providers) {
        if (statusOf(provider.id) == SourceStatus.failed) {
          continue;
        }
        if (_disposed || _currentId != failedId) {
          return;
        }
        if (statusOf(provider.id) != SourceStatus.ready) {
          await _resolve(provider);
        }
        if (_disposed || _currentId != failedId) {
          return;
        }
        if (statusOf(provider.id) == SourceStatus.ready) {
          _setCurrent(provider.id, 0);
          return;
        }
      }
    } finally {
      _advancing = false;
    }
  }

  Future<void> _resolve(SourceProvider provider) {
    return _inflight[provider.id] ??= _doResolve(provider).whenComplete(() {
      _inflight.remove(provider.id);
    });
  }

  Future<void> _doResolve(SourceProvider provider) async {
    _status[provider.id] = SourceStatus.resolving;
    _errors.remove(provider.id);
    _failedStreams.remove(provider.id);
    _notify();
    try {
      final List<SourceStream> streams = await provider.resolve(media).timeout(provider.timeout);
      if (streams.isEmpty) {
        _fail(provider.id, 'Nothing found');
      } else {
        _streams[provider.id] = streams;
        _status[provider.id] = SourceStatus.ready;
      }
    } on TimeoutException {
      _fail(provider.id, 'Timed out');
    } catch (error) {
      _fail(provider.id, describeError(error));
    }
    _notify();
  }

  void _fail(String id, String message) {
    _status[id] = SourceStatus.failed;
    _errors[id] = message;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
