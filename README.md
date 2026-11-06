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

## Player (Phase 3)
- Video playback uses media_kit (libmpv). The native libraries come with `media_kit_libs_video`.
- Details -> "Online stream" lets you paste a direct .m3u8/.mp4 link (optional Referer / User-Agent)
  or play a public test stream. Real provider search arrives in a later phase.
- Keyboard on Windows: Space = play/pause, Left/Right = seek 5 s.

## Android install problems
Every APK build must be signed with the same keystore (secrets above). If the phone still has an
APK that was signed with a different key (for example the debug key of an early build), the phone
shows only "App not installed". Uninstall the old app once, then install.

## BDIX (Phase 4)
- BDIX tab: find servers from the built-in catalog, add by hand, scan an address range, or import a JSON list. See `docs/BDIX_SERVERS.md`.
- Details -> "BDIX server" searches the reachable servers (fastest first). If nothing is found it
  switches to the online stream picker.

## Torrents (Phase 5)
- Engine: **currently a placeholder.** The `libtorrent_flutter` package could not be built in CI
  (its prebuilt binaries were not downloadable). See `docs/TORRENT_ENGINE.md` for the reason and
  how to switch the real engine on. Everything below describes the finished app side.
- Torrents tab: add a magnet link or a link to a .torrent file, pause, resume, remove (deletes
  the downloaded files), or tap to play while it downloads.
- Details -> "Torrent": paste a magnet/.torrent link and it starts playing when buffered.
- The app has no built-in torrent search or source list. Use it only for content you have the
  right to use.
- Licence: `libtorrent_flutter` is GPL-3.0. If you ever distribute the app, the whole app must
  follow GPL-3.0 terms.
- Limits: on Android the system may stop the app (and the torrent) when it is in the background.
  A foreground service is not added yet.

## Player diagnostics
Player -> info button (i): shows the stream address and the player log. "Copy" puts it on the
clipboard. "Software decoding" restarts the player without GPU video output, which fixes black
screens on some phones.

## Sources and the Watch button
- Details -> **Watch** opens the player with a button per source ([BDIX] [Internet Archive] [custom]).
  Sources are tried by priority; if one finds nothing, takes too long (default 4 s to find a
  stream, 15 s to start playing) or fails, the next one is used. Tap a button to switch by hand.
- Built-in sources: BDIX servers and Internet Archive (public domain / Creative Commons).
- Add your own: `docs/ADDING_SOURCES.md` (JSON templates in `assets/custom_sources.json`, or a
  Dart class plus one line in `source_providers.dart`).
- Metadata: AniList, then Jikan, then Kitsu for anime; TMDB, then TVmaze for series (series work
  without a TMDB key); TMDB for movies.

## BDIX speed and deep folders
See `docs/BDIX_SERVERS.md`: nested folder search with year/letter buckets, listing cache,
background warm-up, search started when results or a title page appear, mirrors, browser
headers, and page-to-stream resolving for "Play a link" and `"page": true` sources.

## Jellyfin / Emby servers
BDIX tab -> Add server or Find servers: Jellyfin and Emby servers are recognised and searched
through their API (guest user or the login you enter). BDIX tab menu -> "Check a server" tells
what an address is (file listing, Jellyfin/Emby, custom website). See `docs/BDIX_SERVERS.md`.

## Phase 6: speed, memory, release
- Posters are cached on disk (`ImageDiskCache`) and decoded at display size; decoded images are
  limited to 150 images / 80 MB; BDIX caches and images are dropped on a low-memory warning;
  tabs are built when first opened. Settings (gear on Home): version, cache sizes, error log.
- Release pipeline: push a tag `v<version>` -> `.github/workflows/release.yml` builds everything,
  checks the APKs and publishes a GitHub Release. See `docs/RELEASE.md`.

## Mouse
Carousels (Home and Search) can be dragged with the mouse. On Windows, macOS and Linux they also
have left and right buttons (shown only when there is more to scroll); Shift plus the mouse wheel
scrolls them too.
