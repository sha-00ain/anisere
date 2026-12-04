# Torrent engine

The app talks to torrents through the `TorrentEngine` interface
(`lib/features/torrent/data/torrent_engine.dart`).

## Active implementation: `DartTorrentEngine`

Production builds use `DartTorrentEngine` (`lib/features/torrent/data/dart_torrent_engine.dart`),
a pure-Dart BitTorrent engine backed by `dtorrent_task_v2` and a loopback-only (`127.0.0.1`)
HTTP Range streaming bridge (`lib/features/torrent/data/torrent_http_bridge.dart`):

- Supports magnet links, `.torrent` URLs, and local `.torrent` files.
- Fetches magnet metadata and discovers peers via embedded trackers and public trackers.
- Lists files, allows per-file priority (`Skip`, `Low`, `Normal`, `High`), and picks the largest
  video file or a user-selected file for streaming.
- Uses sequential piece selection (`SequentialConfig.forVideoStreaming()`) plus initial/tail
  (MP4 `moov` atom) and seek-driven piece prioritization.
- Serves local HTTP `GET`/`HEAD` and `206 Partial Content` Range requests to `media_kit` using a
  per-session random token on `127.0.0.1`.
- Syncs streamable torrent files into `DownloadManager` so completed files appear in the Offline
  Library alongside HTTP/BDIX downloads.

## Why `libtorrent_flutter` is not used

The native `libtorrent_flutter` package could not build in CI because its prebuilt native
release binaries were unavailable and building from source fails without OpenSSL/Boost.
`lib/features/torrent/data/libtorrent_engine.dart` remains only as an unused fallback/test
reference (`unavailable_torrent_engine_test.dart`).

## Known limitations

- On Android, background OS restrictions may pause or stop active torrents when the app is
  backgrounded (a foreground service is not yet implemented).
- Pure-Dart `dtorrent_task_v2` throughput and peer-discovery speed depend on peer availability
  and network conditions (NAT/firewall).
