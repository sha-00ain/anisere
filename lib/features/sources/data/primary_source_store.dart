import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which source worked last, so the next title opens it straight away instead of
/// searching every source again.
class PrimarySourceStore {
  const PrimarySourceStore();

  static const String _key = 'primary_source_id_v1';

  /// The id of the remembered primary source, or null.
  Future<String?> read() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key);
  }

  Future<void> write(String id) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, id);
  }

  /// Forgets the primary source, but only when it is [id] (a newer choice stays).
  Future<void> clearIf(String id) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_key) == id) {
      await prefs.remove(_key);
    }
  }
}
