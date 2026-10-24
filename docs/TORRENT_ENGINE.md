# Torrent engine

The app talks to torrents through the `TorrentEngine` interface
(`lib/features/torrent/data/torrent_engine.dart`). The file
`lib/features/torrent/data/libtorrent_engine.dart` is currently a **placeholder**: adding a
torrent shows "Torrent support is not included in this build yet." Everything else (Torrents tab,
play dialog, controller, tests) is finished and uses the interface.

## Why
The package `libtorrent_flutter` 2.0.0 downloads its native files from a GitHub release at build
time. In CI that download answered with an HTTP error for every platform, the package then tried
to build libtorrent from source, and that fails without OpenSSL/Boost:

- Android: `fatal error: 'openssl/err.h' file not found`
- Windows: `Could not find a package configuration file provided by "LibtorrentRasterbar"`

## Switch the real engine on later
1. Open https://github.com/ayman708-UX/libtorrent_flutter/releases in a browser. Check that the
   release of the version you want has files such as `android-native-lib-arm64-v8a.zip` and a
   Windows zip. If the release is empty or missing, the package cannot build in CI.
2. Add to `pubspec.yaml` under dependencies, with an exact version that has release files
   (for example `libtorrent_flutter: 1.9.9`).
3. Replace the content of `lib/features/torrent/data/libtorrent_engine.dart` with
   `docs/torrent/libtorrent_engine.dart.txt` (written for version 2.0.0; check the API of the
   version you pick, `StreamInfo.bufferPct` for example is 0 to 1 in 2.0.0).
4. Push and read the Android and Windows build logs.

The package is GPL-3.0.
