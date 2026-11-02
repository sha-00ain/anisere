/// Build-time configuration, injected with `--dart-define` (see the CI workflow).
class AppConfig {
  const AppConfig._();

  /// TMDB v3 API key. Empty when the `TMDB_API_KEY` secret is not set.
  static const String tmdbApiKey = String.fromEnvironment('TMDB_API_KEY');

  /// The version of the build (`0.7.0+8`), set by the CI with `--dart-define=APP_VERSION`.
  static const String appVersion = String.fromEnvironment('APP_VERSION', defaultValue: 'dev');
}
