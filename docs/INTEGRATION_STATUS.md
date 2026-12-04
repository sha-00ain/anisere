# AniSere provider integration status

This file distinguishes working app integrations from endpoint references recovered from the two analyzed apps. A URL in the catalog is not automatically a playable provider: some endpoints require undocumented request bodies, short-lived tokens, signed headers, episode IDs, or a site-specific embed resolver.

## Wired into the app

- **BDIX:** retained as a built-in source, but no longer opened first: instant embed servers and the remembered primary source come before it, because a BDIX search can take up to 40 s. The crawler now sends browser-like headers, probes configured media paths, treats HTTP 401/403 as reachable servers, crawls deep nested folders and unknown category names, recognises year/decade/letter/letter-range/numeric-range buckets, follows same-origin static HTML/watch pages, submits detected GET search forms, follows iframe pages and extracts direct media URLs embedded in HTML. The request/depth budgets and page cache remain bounded.
- **IPTV-org Bangladesh:** `https://iptv-org.github.io/iptv/countries/bd.m3u` is loaded by the Live TV tab. M3U channel metadata and VLC user-agent/referer options are parsed. A channel may still be offline or geo-restricted.
- **TMDB:** existing metadata API remains. Added drama discovery by origin country (`KR`, `CN`, `JP`, `PK`) and TMDB TV season/episode retrieval.
- **AniList, Jikan, Kitsu, TVmaze:** existing metadata integrations remain.
- **Player:** existing MediaKit audio, subtitle and video track selection remains available. Series detail pages expose TMDB seasons and episode selection.
- **Download Manager (Phase 22):** wired to Media Details, Player SourceBar, Home, Library, Torrents, and Settings. Supports priority queuing, HTTP Range pause/resume, subtitle downloading, persistence, and offline playback.
- **Torrent Engine (Phase 24):** `DartTorrentEngine` (`dtorrent_task_v2`) + `TorrentHttpBridge` (`127.0.0.1` HTTP Range server) wired to `TorrentsScreen`, `DetailsScreen`, `PlayerScreen`, and `DownloadManager`.

## Removed from playable source registry

- Internet Archive was removed because the request was to remove old source integrations except BDIX. Its implementation and test were removed. The generic template/page resolver infrastructure remains available for new sources.

## Catalogued for provider-specific resolver work

The Settings → Provider integrations page contains the recovered base URLs and route references for:

- MovieBox / Aoneroom and related hosts (`moviebox.ph`, `themoviebox.xyz`, `cinejoy.pk`, `cinejoy.to`, `downloads.wing.st`)
- HiAnime, MegaPlay, MZFI, Vidnest and Vixsrc
- Streamed.pk, GBPlayer / Sportzfy, Bongo Sports, Custom Sports and FIFA / FIFA+
- Flaxfer / Freaky / Stela / VZ, MLBD, BanglaSub, Rtally and 4KHDHub
- Hamyra Live TV and sports worker feeds, including HLS / segment proxy routes
- Thunder Nexus / Mahmud Hasan stream hosts and YouTube / Innertube references
- IPTV-org India and the previously discovered BDIX playlist reference

These are intentionally marked as requiring provider-specific resolvers where appropriate. The Hamyra worker feed uses signed `X-Hamyra-Ts` / `X-Hamyra-Sig` headers; its signing contract is not available in this project. MovieBox/Aoneroom, Vixsrc and several embed hosts also need provider request schemas, session/token extraction or episode-specific resolution. No guessed authentication, DRM bypass, or fabricated playable URL is added.

## BDIX crawler limitations

- JavaScript-only single-page apps, POST-only search, CAPTCHA/login flows and DRM-protected players need a site-specific adapter; an interactive browser session cannot be reproduced by a plain HTTP crawler.
- The crawler is intentionally bounded (180 listing/page requests per server search, depth 12, and a separate 100-request media-collection budget). A very large server may need a longer search or a narrower configured media path.
- Direct stream availability, server-side referer rules, codecs and network routing still depend on the particular ISP/server.

## Validation

- JSON assets and `pubspec.yaml` asset references were checked in the working environment.
- Flutter/Dart SDK was not installed in the working environment, so `flutter analyze`, `flutter test`, and platform builds could not be run locally. Added regression tests cover modern HTML portals, GET search forms, embedded media extraction, numeric category ranges and protected-server probing. GitHub Actions remains the compile/test gate.

## Additional references recovered from the Sowflix APK

The separately supplied `apktool-output (3).zip` contains these streaming-related references in app-owned classes:

- `StreamAutoResolverKt`: VidFast movie/TV embed URL builder (`vidfast.pro`), VidSrc movie/TV embed URL builder (`vidsrc.sh`), and a custom `sowflix://server3-stream` failover marker.
- `Movie.getStreamUrl()`: VidLink movie/TV URL builder (`vidlink.pro`).
- `Server3StreamResolverKt` / `Server3StreamHtmlKt`: HindiLinks4u search-page resolver (`hindilinks4u.chat`), which searches by title, extracts provider embed pages and looks for HLS manifests. The original APK also references a third-party Worker and public CORS proxy endpoints in this flow.
- `DownloadHelper`: `dl.vidsrc.vip` movie/TV fallback embed URLs. This is catalogued as a download-helper reference, not treated as a confirmed standalone streaming provider.
- `TmdbScraperService`: TMDB website/image endpoints are metadata/catalog functions, not counted as playable streaming providers.

### Added to AniSere

- VidFast, VidLink and VidSrc are registered as provider-owned embed-page sources for TMDB movie/TV records. The app opens these pages in its existing WebView embed player; it does not extract protected manifests, use the reference app's third-party proxy workers, or bypass provider restrictions.
- Embed streams are now routed to `EmbedPlayerView` rather than being passed to the native direct-media player. This corrects the previous path where an HTML embed URL could be treated as a video file.
- Provider directory and theme now use an original charcoal / ruby / amber visual system inspired by the reference app's cinematic contrast, without copying its screens or branding.

### Partially wired / reference-only

- HindiLinks4u / Server 3 is wired as a best-effort direct-HTTP adapter for TMDB movie records. It searches the public title page, ranks matching cards, then uses provider-owned embed pages; when a manifest is plainly exposed in the embed HTML it can pass that HLS URL to the native player. It does not use the reference APK's third-party Worker or public CORS proxy relays. If the site requires those relays, scripts, login or other restricted behavior, the adapter returns no result rather than bypassing it.
- `dl.vidsrc.vip` is retained as a reference-only download fallback because the APK uses it from its download helper, not as a confirmed general stream provider.
- All provider hosts can change, be unavailable, require an account, or restrict playback by region. The URL patterns are source-code observations, not a guarantee of current availability or permission to access content.
