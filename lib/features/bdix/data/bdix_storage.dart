import 'package:shared_preferences/shared_preferences.dart';

/// Where the server list is persisted.
abstract class BdixStorage {
  Future<String?> read();

  Future<void> write(String value);
}

class PrefsBdixStorage implements BdixStorage {
  PrefsBdixStorage() : _prefs = SharedPreferencesAsync();

  static const String _key = 'bdix_servers_v1';

  final SharedPreferencesAsync _prefs;

  @override
  Future<String?> read() => _prefs.getString(_key);

  @override
  Future<void> write(String value) => _prefs.setString(_key, value);
}
