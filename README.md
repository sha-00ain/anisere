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
- The player supports direct .m3u8/.mp4 links, source switching, audio tracks, subtitle tracks and quality selection. Provider-specific search/resolvers are tracked in Settings → Provider integrations.
- Keyboard on Windows: Space = play/pause, Left/Right = seek 5 s.

## Android install problems
Every APK build must be signed with the same keystore (secrets above). If the phone still has an
APK that was signed with a different key (for example the debug key of an early build), the phone
shows only "App not installed". Uninstall the old app once, then install.

## Drama and Live TV
- Drama tab: All Drama, K-Drama, C-Drama, J-Drama and P-Drama filters powered by TMDB discover.
- TMDB TV details show seasons and episode lists; choosing an episode starts a source lookup using the selected episode title.
- Live TV loads the public IPTV-org Bangladesh M3U playlist. Channel playback depends on each channel stream being online and compatible.

## BDIX (Phase 4)
- BDIX tab: find servers from the built-in catalog, add by hand, scan an address range, or import a JSON list. See `docs/BDIX_SERVERS.md`.
- Details -> "BDIX server" searches the reachable servers (fastest first). If nothing is found it
  switches to the online stream picker.

## Torrents (Phase 5 & Phase 24)
- Engine: **DartTorrentEngine** (`dtorrent_task_v2` pure Dart) + loopback HTTP Range bridge (`127.0.0.1`) for `media_kit` playback.
- Torrents tab: add a magnet link, a `.torrent` URL, or a local `.torrent` file; inspect files and set per-file priorities; pause, resume, remove (deletes downloaded files), or tap to stream while it downloads.
- Details -> "Torrent": paste a magnet/`.torrent` link or local file path and it starts playing when buffered.
- The app has no built-in torrent search or source list. Use it only for content you have the right to use.
- Limits: on Android the system may stop the app (and the torrent) when it is in the background. A foreground service is not added yet.

## Download Manager & Offline Library (Phase 22)
- Accessible from Home, Library, Torrents, Settings, Media Details ("Download"), and the Video Player SourceBar ("Download").
- Supports priority queuing (`High`, `Normal`, `Low`), configurable concurrency (1–4), pause/resume with HTTP `Range` + `If-Range` verification, automatic exponential-backoff retry on transient errors, subtitle downloading, duplicate detection, orphaned `.part` cache cleanup, and offline playback via `PlayerScreen`.

## Player diagnostics
Player -> info button (i): shows the stream address and the player log. "Copy" puts it on the
clipboard. "Software decoding" restarts the player without GPU video output, which fixes black
screens on some phones.

## Sources and the Watch button
- Details -> **Watch** opens the player with a button per source: SERVERS (instant embedded players) and LIBRARY (BDIX, Hindi • Server 3, custom providers). The source that worked last opens first.
  Sources are tried by priority; if one finds nothing, takes too long (default 4 s to find a
  stream, 15 s to start playing) or fails, the next one is used. Tap a button to switch by hand.
- Built-in source registry: BDIX, VidNest, Vixsrc, VidFast, VidLink, VidSrc and Hindi • Server 3 (best-effort direct HTTP). Additional provider endpoints are catalogued under Settings → Provider integrations; resolvers are added only when their request/episode formats are known.
- Add your own: `docs/ADDING_SOURCES.md` (JSON templates in `assets/custom_sources.json`, or a
  Dart class plus one line in `source_providers.dart`).
- Metadata: AniList, then Jikan, then Kitsu for anime; TMDB, then TVmaze for series (series work
  without a TMDB key); TMDB for movies.

## BDIX speed and deep folders
See `docs/BDIX_SERVERS.md`: deep folder and HTML-portal crawling with year/letter/numeric-range buckets, GET search forms, embedded media URL extraction, listing cache,
background warm-up, search started when results or a title page appear, mirrors, browser
headers, and page-to-stream resolving for "Play a link" and `"page": true` sources.

## FTP media links
- Direct `ftp://` video URLs can be pasted into **Play a stream** or configured as URL templates
  in `assets/custom_sources.json`; playback is delegated to libmpv.
- This does not yet provide FTP folder browsing/search, FTPS, or SFTP. Classic FTP is unencrypted;
  use only anonymous FTP or a trusted private network. See `docs/FTP_STREAMS.md`.

## Ctent APK compatibility
- The supplied APK declares CyberFTP, CircleFTP, File Server, FTP Portal, Emby, Jellyfin, Media
  Site, Anime Site, Website, Unknown and Cloud server types.
- AniSere's current HTTP directory, portal, Jellyfin/Emby, embed and direct-link support is listed
  in `docs/CTENT_COMPATIBILITY.md`. CyberFTP/CircleFTP catalog API playback needs the exact
  authorized server response contract; incomplete decompiled fragments are not treated as a
  reliable stream API.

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


## Sowflix reference source compatibility
- The additional Sowflix APK yielded VidFast, VidLink and VidSrc movie/TV embed URL patterns; these are now registered as provider-owned embed sources.
- HindiLinks4u / Server 3 is a best-effort direct-HTTP movie adapter. It does not use the APK's third-party Worker or public CORS proxy relays.
- `dl.vidsrc.vip` is listed as a download-helper reference only, not treated as a verified streaming source.
- See `docs/SOWFLIX_REFERENCE_AUDIT.md` for the source-by-source evidence and limits.
