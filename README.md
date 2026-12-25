# AniSere (React Web App)

A full-stack React + TypeScript + Vite + Express rewrite of the **AniSere** Flutter streaming app, preserving its dark cinema aesthetic, discovery catalogs, Live TV, BDIX server management, library tracking, and playback flows.

## Features

- **Home, Search & Drama Discovery**: Trending anime (AniList with Jikan and Kitsu fallbacks), movies, TV series, and K-Drama/regional dramas (TMDB with TVmaze fallback for series).
- **Details & Episode Picker**: Full synopsis, ratings, season/episode navigation, favorites, watchlist, and continue-watching progress stored in `localStorage`.
- **Playback & Source Bar**: Built-in HLS (`hls.js`) and HTML5 video player, embedded provider source switcher, and custom direct/embed URL playback.
- **Live TV**: M3U and JSON channel playlist syncing via `/api/live/source/:id` with bundled seed fallback, category filtering, favorites, recents, and stream probing.
- **BDIX Server Manager**: Seeded and custom HTTP directory/Jellyfin/Emby servers, health probing, server inspection, catalog browser, CIDR range scanner, and JSON import.
- **Library, Downloads & Torrents**: Watchlist/favorites/history library, queued download manager with priority/concurrency controls, and saved torrent queue.
- **Provider Directory & Settings**: Searchable catalog of streaming/metadata sources, TMDB server configuration status, and local cache/log controls.

## Environment Variables

Copy `.env.example` to `.env` if you want to enable TMDB-powered movie, drama, and full TV metadata:

```env
TMDB_API_KEY=your_tmdb_api_key_here
PORT=3000
```

Without `TMDB_API_KEY`, anime discovery (AniList/Jikan/Kitsu), series search fallback (TVmaze), Live TV, BDIX tools, Library, and custom URL playback continue to work.

## Scripts

```bash
npm install
npm run dev    # Runs Express + Vite dev middleware on port 3000
npm run build  # Builds production client bundle into dist/
npm run start  # Runs production Express server (node server.ts)
npm run lint   # Runs TypeScript type-checking (tsc --noEmit)
```

## Browser Limitations

- **BitTorrent P2P Engine**: The original native `dtorrent_task_v2` engine requires raw TCP/UDP sockets and cannot run in a browser; the Torrents tab preserves your saved magnet/`.torrent` queue only.
- **Offline Filesystem Downloads**: Background chunked downloads to disk are unavailable in the browser; queued items open directly via browser download links.
- **CORS & Mixed Content**: Some external HTTP streams or IPTV channels may be blocked by browsers on HTTPS origins or without CORS headers.
