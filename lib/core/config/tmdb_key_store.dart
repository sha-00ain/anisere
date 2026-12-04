import 'package:anisere/core/config/app_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps a TMDB API key typed in the app, for builds made without the `TMDB_API_KEY` secret.
class TmdbKeyStore {
  const TmdbKeyStore();

  static const String _key = 'tmdb_api_key_v1';

  Future<String?> read() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key);
  }

  Future<void> write(String value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (value.isEmpty) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, value);
    }
  }
}

/// The TMDB key in use: the build secret when there is one, else the key typed in Settings.
class TmdbApiKeyNotifier extends Notifier<String> {
  @override
  String build() {
    if (AppConfig.tmdbApiKey.isEmpty) {
      Future<void>.microtask(_loadStored);
    }
    return AppConfig.tmdbApiKey;
  }

  Future<void> _loadStored() async {
    try {
      final String? stored = await const TmdbKeyStore().read();
      if (stored != null && stored.isNotEmpty && state.isEmpty) {
        state = stored;
      }
    } catch (error) {
      debugPrint('TMDB key not loaded: $error');
    }
  }

  /// Saves a key typed by the user. An empty text removes it.
  Future<void> save(String value) async {
    final String key = value.trim();
    await const TmdbKeyStore().write(key);
    state = key.isEmpty ? AppConfig.tmdbApiKey : key;
  }
}

final NotifierProvider<TmdbApiKeyNotifier, String> tmdbApiKeyProvider =
    NotifierProvider<TmdbApiKeyNotifier, String>(TmdbApiKeyNotifier.new);
