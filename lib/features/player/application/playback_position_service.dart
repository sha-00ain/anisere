import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PlaybackRecord {
  const PlaybackRecord({
    required this.id,
    required this.positionMs,
    required this.durationMs,
    required this.updatedAt,
    this.completed = false,
  });

  final String id;
  final int positionMs;
  final int durationMs;
  final DateTime updatedAt;
  final bool completed;

  double get progress => durationMs > 0 ? (positionMs / durationMs).clamp(0.0, 1.0) : 0.0;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'positionMs': positionMs,
        'durationMs': durationMs,
        'updatedAt': updatedAt.toIso8601String(),
        'completed': completed,
      };

  factory PlaybackRecord.fromJson(Map<String, dynamic> json) => PlaybackRecord(
        id: json['id'] as String,
        positionMs: json['positionMs'] as int? ?? 0,
        durationMs: json['durationMs'] as int? ?? 0,
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
        completed: json['completed'] as bool? ?? false,
      );
}

class PlaybackPositionService {
  static const String _prefKey = 'playback_positions_v1';

  Future<void> savePosition({
    required String id,
    required Duration position,
    required Duration duration,
  }) async {
    if (id.isEmpty) return;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Map<String, dynamic> all = _getAll(prefs);

    final bool isCompleted = duration.inSeconds > 0 &&
        (position.inSeconds / duration.inSeconds >= 0.90 ||
            duration.inSeconds - position.inSeconds <= 15);

    final PlaybackRecord record = PlaybackRecord(
      id: id,
      positionMs: isCompleted ? 0 : position.inMilliseconds,
      durationMs: duration.inMilliseconds,
      updatedAt: DateTime.now(),
      completed: isCompleted,
    );

    all[id] = record.toJson();
    await prefs.setString(_prefKey, jsonEncode(all));
  }

  Future<PlaybackRecord?> getRecord(String id) async {
    if (id.isEmpty) return null;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Map<String, dynamic> all = _getAll(prefs);
    final Object? data = all[id];
    if (data is Map<String, dynamic>) {
      return PlaybackRecord.fromJson(data);
    }
    return null;
  }

  Future<Duration?> getSavedPosition(String id) async {
    final PlaybackRecord? record = await getRecord(id);
    if (record == null || record.completed || record.positionMs <= 5000) {
      return null;
    }
    return Duration(milliseconds: record.positionMs);
  }

  Future<void> clearPosition(String id) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Map<String, dynamic> all = _getAll(prefs);
    if (all.containsKey(id)) {
      all.remove(id);
      await prefs.setString(_prefKey, jsonEncode(all));
    }
  }

  Map<String, dynamic> _getAll(SharedPreferences prefs) {
    final String? raw = prefs.getString(_prefKey);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return <String, dynamic>{};
  }
}

final playbackPositionServiceProvider = Provider<PlaybackPositionService>((Ref ref) {
  return PlaybackPositionService();
});
