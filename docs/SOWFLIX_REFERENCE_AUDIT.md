# Sowflix APK source audit

Reference: the user-supplied `apktool-output (3).zip` decompilation. Findings below are based on app-owned `com/example/...` smali classes, not third-party library strings. A URL pattern in static code is evidence of a reference, not proof that the host is currently online or that its content is licensed/available.

## Streaming source patterns

| Source | Evidence in decompiled app | URL pattern recovered | AniSere status |
|---|---|---|---|
| VidFast | `ui/player/StreamAutoResolverKt.smali` | Movie: `https://vidfast.pro/movie/{tmdbId}?autoPlay=true`; TV: `https://vidfast.pro/tv/{tmdbId}/{season}/{episode}?autoPlay=true` | Added to the source registry as an embed-page provider |
| VidLink | `model/Movie.smali` (`getStreamUrl`) | Movie: `https://vidlink.pro/movie/{tmdbId}?autoplay=true`; TV: `https://vidlink.pro/tv/{tmdbId}/{season}/{episode}?autoplay=true` | Added to the source registry as an embed-page provider |
| VidSrc | `ui/player/StreamAutoResolverKt.smali` (`buildServer4VidSrcUrl`) | Movie: `https://vidsrc.sh/embed/movie?tmdb={tmdbId}`; TV: `https://vidsrc.sh/embed/tv?tmdb={tmdbId}&season={season}&episode={episode}` | Added to the source registry as an embed-page provider |
| HindiLinks4u / Server 3 | `ui/player/Server3StreamResolverKt.smali`, `Server3StreamHtmlKt.smali` | Search page: `https://hindilinks4u.chat/?s={title}`; detail page contains embed links shaped like `/{embed-}{10..14-char-code}.html`; embed page may expose an HLS `.m3u8` URL | Added as a best-effort direct-HTTP movie source; it does not use the APK's proxy relay |
| VidSrc download fallback | `ui/player/DownloadHelper.smali` | `https://dl.vidsrc.vip/movie/{id}` and `/tv/{id}` | Catalogued only; the class uses these as download-helper fallback embeds, not as a confirmed general streaming provider |

## Other network references that are not counted as streaming providers

- `data/remote/TmdbScraperService.smali` uses TMDB website/image URLs for catalog, search and metadata. These are metadata endpoints, not playback sources.
- `ui/screens/MainActivityKt.smali` defines `MOVIE_START_URL` as `https://asiafilm.org/4/94bcef89a2cb310857af2712847832d0`. The `startMovie` method launches it using Android `ACTION_VIEW`; the decompilation does not establish it as a reusable movie stream provider.
- `Server3StreamHtmlKt.smali` references a third-party Worker and public CORS relays (`test.cors.workers.dev`, `api.codetabs.com`, `api.allorigins.win`) to fetch/search/resolve the Server 3 pages. These relay endpoints are not added to AniSere.
- `SowflixStreamJsBridge.smali` references `sowflixhindi.vercel.app` as a bridge/player origin. It is not an independent catalog source and is not copied into AniSere.

## What changed in AniSere

1. Added `VidFastSourceProvider`, `VidLinkSourceProvider` and `VidSrcSourceProvider` to the existing `sourceProvidersProvider` registry.
2. Added `HindiLinks4uSourceProvider` for TMDB movie records. It uses direct HTTPS requests, title matching, the embed URL pattern observed in the APK, and an HLS URL only when plainly present in the provider page. If the provider requires the original app's proxy infrastructure, script execution, login, or other restricted behavior, the adapter does not attempt to bypass that requirement.
3. Fixed the source-player routing: `SourceStream.isEmbed == true` now opens `EmbedPlayerView` (WebView) instead of sending an HTML page to libmpv as if it were a media file.
4. Added provider catalog entries for all five references above, with the download-only item clearly marked.
5. Updated the app's visual system to charcoal, ruby and amber and redesigned the Home hero and Source Library screen. The result uses a different layout and AniSere branding rather than reproducing Sowflix screens.

## Important limits

- The URL shapes are recovered from one APK build and may change at any time.
- The source adapter does not guarantee availability, permission to access a title, or successful playback.
- VidFast, VidLink and VidSrc are provider-owned embed pages. AniSere does not scrape their player internals, extract protected manifests, defeat DRM, or relay their traffic.
- HindiLinks4u's resolver is best-effort and direct-only. It is not a full recreation of the reference app's Worker/CORS-proxy chain.
- No proprietary source code, app branding, Firebase configuration, credentials, or private tokens were copied from the decompilation.


## Player mechanism recovered from the APK (Phase 25)

Source: `ui/screens/StreamingPlayerScreenKt` (WebView setup and `WebViewClient`) and
`ui/player/StreamAutoResolverKt` (`buildAutoServerOrder`, `buildFailoverStreamUrls`).

| What the APK does | AniSere |
|---|---|
| No search. The server address is built from the TMDB id and the WebView loads it straight away. Order for movies: VidFast, VidLink, Server 3 (HindiLinks4u), VidSrc; for TV: VidFast, VidLink, VidSrc. | `SourceProvider.instant` marks sources that only build an address. The session opens instant sources first, so the old BDIX search (priority 10, 40 s timeout) no longer blocks playback. |
| WebView: JavaScript, DOM storage, `mediaPlaybackRequiresUserGesture = false`, pop-up windows off, hardware layer. | `EmbedPlayerView` sets JavaScript, `setMediaPlaybackRequiresUserGesture(false)` and a black background. |
| On every page start: `window.open` returns null, `serviceWorker.register` is rejected, `requestMediaKeySystemAccess` is rejected and `setMediaKeys` is a no-op (so players fall back to non-DRM streams). | Same script, run in `onPageStarted`. |
| On page finish: play every `<video>`, click the player's play button. | Same, with a muted retry only when the browser refuses sound. |
| Main-frame error, HTTP error or SSL error moves to the next server (`handleServerFailure`). | Main-frame error, a 25 s load watchdog and a 10 s "is there a player on the page" check call `SourceSession.reportFailure`. |
| Full-screen requests from the page are handled by a `WebChromeClient` (`onShowCustomView`). | `AndroidWebViewController.setCustomWidgetCallbacks` shows the page's full-screen view on a black landscape route. Without it the full-screen view is never displayed and the screen stays white. |

Not ported: capturing `.m3u8` requests (`shouldInterceptRequest`) to play them in the native
player, the Server 3 Worker/CORS relays, and the JavaScript bridge. The embedded page keeps its own
player. `webview_flutter` has no request-interception API and the player runs in a cross-origin
iframe, so the capture would need custom native Android code.

### Windows and anime (Phase 26)

- Windows uses `webview_windows` (WebView2) through `WindowsEmbedView`, with the same failover
  checks. It needs the Edge WebView2 Runtime. Element full screen fills the player area only.
- Anime from AniList/Jikan/Kitsu are matched to a TMDB record by title (`TmdbAnimeMapper`), so
  VidFast, VidLink, VidSrc and Vixsrc can play them (`TmdbMappedSource`). The season comes from
  the title; episode numbers pass through unchanged, so long-running shows with absolute
  numbering can open a different episode. Needs a TMDB API key.

### Primary source

The source that worked last is stored (`PrimarySourceStore`, key `primary_source_id_v1`) and opens
first next time. A source is stored when the user taps it, or when its page loaded and looked like a
player 10 seconds later. A source that fails is forgotten.


## Phase 27: speed, Home, Live TV, sources

- **Open at once.** When a title's details open, `SourceSessionCache` creates its session and
  starts it in the background: the primary source is chosen and its player page starts loading
  (`EmbedPageCache` on Android/iOS, the shared `WindowsWebHost` on Windows, silent until the player
  shows). Pressing Watch then shows a loaded player. The other sources are checked in the
  background and stay under the player.
- **Windows back crash.** The WebView2 controller is created once and never disposed
  (`WindowsWebHost`); leaving the player loads a blank page. Disposing it while its view was still
  on screen could close the app.
- **Sources.** Seven more TMDB-id embed servers (`extra_embed_sources.dart`), MovieBox and HiAnime
  as websites opened on their search page (`web_site_sources.dart`; never opened automatically,
  never remembered as primary), SUB/DUB for VidNest anime (`SourceStream.audio`).
- **BDIX.** The search used the title the app shows for an episode ("One Piece Episode 3"), which
  matches no folder. It now searches `baseTitle(...)`. Failure reasons are shown under the source
  buttons.
- **Live TV.** The playlists in `liveSources` (the open-source `abusaeeidx/Mrgify-BDIX-IPTV`
  repository, which is updated every few minutes, plus iptv-org) are downloaded in the background
  every 20 minutes; every channel is probed and only working ones are shown (`LiveTvController`).
  The M3U parser handles `#EXTVLCOPT` lines before or after the address, repeated name counters
  and `hls://` links.
- **TMDB key.** Settings and the Home banner accept a TMDB key typed in the app
  (`TmdbApiKeyNotifier`), for builds without the `TMDB_API_KEY` secret.

## Phase 28: watch page, BDIX episodes, Live TV sources

- **Watch page.** Seasons (or the seasons, movies, OVAs and side stories of an anime, oldest first,
  from AniList relations) above the sources, the episode list below. Sources with SUB/DUB/dual
  audio are listed in one row per audio. Opening an episode from Details now sets the season and
  episode numbers (before, every episode of a series opened as S01E01).
- **Embed pages.** Redirects are followed for 8 seconds after a page loads (providers redirect to
  their real player); later main-frame jumps to other sites (pop-ups) are blocked. A page that is
  already at 50 % is not failed by the 25 s timer. The "empty page" rule is gone.
- **BDIX.** Searches the title, the title without season words, the part before a subtitle and the
  other names (up to six); for a series the files of the wanted episode come first.
- **Live TV sources.** `liveSources` in `live_tv_controller.dart`: Source 1 (Mrgify M3U), Source 2
  (Priofy JSON, `priofytv/Priofy-Data`, with a copy in `assets/live_tv_seed.json` and a lookup of
  the repository when the file moves), Source 3 (iptv-org). Each source has its own channels and
  categories; the chosen source is checked in the background every 20 minutes, others when opened.
  To add a source, add an entry to `liveSources` (`m3u` or `json`).
- **Crash log.** `AppLog` also writes to a file; Settings > Copy log includes the previous run.
