/// Build-time configuration, injected with `--dart-define` (see the CI workflow).
class AppConfig {
  const AppConfig._();

  /// TMDB v3 API key. Empty when the `TMDB_API_KEY` secret is not set.
  static const String tmdbApiKey = String.fromEnvironment('TMDB_API_KEY');
}
