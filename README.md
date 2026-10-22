# AniSere

Cross-platform (Android, iOS, Windows) anime / movie / TV streaming app built with Flutter.
All builds run on GitHub Actions. Nothing is built locally.

## How CI works
- `flutter analyze` and `flutter test` run first. If they fail, no build starts.
- Android, iOS and Windows platform folders are generated in CI (`flutter create`) and patched by
  `tools/prepare_platform.py`. They are not stored in the repo.
- Artifacts: `anisere-android` (APKs), `anisere-windows` (zip), `anisere-ios` (unsigned IPA).

## One-time setup
1. Run the **Generate Android Keystore** workflow, download the artifact, add its three values as
   repository secrets (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`),
   then delete the artifact. Keep a private backup of the values.
2. Add a TMDB API key (free, needed for movies and TV series; anime works without it):
   themoviedb.org -> Settings -> API -> copy the "API Key" (v3 auth) and save it as the repository
   secret `TMDB_API_KEY`. It is passed to the app at build time with `--dart-define`.
3. iOS builds run only on `v*` tags or when started manually with "Also build iOS" ticked.
