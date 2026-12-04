import 'dart:ui';

import 'package:anisere/features/media/domain/media_model.dart';

/// External subtitle track to load alongside a video stream.
class ExternalSubtitle {
  const ExternalSubtitle({
    required this.url,
    required this.label,
    this.language,
  });

  final String url;
  final String label;
  final String? language;
}

/// Everything the player needs to start a stream. Online providers, BDIX mirrors and the
/// local torrent proxy (`http://127.0.0.1:port/...`) will all produce one of these.
class PlaybackSource {
  const PlaybackSource({
    required this.url,
    required this.title,
    this.headers = const <String, String>{},
    this.subtitles = const <ExternalSubtitle>[],
    this.startPosition,
    this.mediaId,
    this.seasonNumber,
    this.episodeNumber,
    this.hasNextEpisode = false,
    this.onNextEpisode,
    this.introStart,
    this.introEnd,
    this.outroStart,
    this.outroEnd,
    this.isLive = false,
    this.isLocalFile = false,
    this.media,
  });

  final String url;
  final String title;

  /// Extra HTTP headers (Referer, User-Agent, ...) sent with every request.
  final Map<String, String> headers;

  /// External subtitle tracks.
  final List<ExternalSubtitle> subtitles;

  /// Starting position to resume from.
  final Duration? startPosition;

  /// Unique identifier of the media item (e.g. TMDB id, AniList id).
  final String? mediaId;

  /// TV / Anime season number if applicable.
  final int? seasonNumber;

  /// TV / Anime episode number if applicable.
  final int? episodeNumber;

  /// Whether there is a subsequent episode available.
  final bool hasNextEpisode;

  /// Callback to play the next episode.
  final VoidCallback? onNextEpisode;

  /// Optional intro start timestamp.
  final Duration? introStart;

  /// Optional intro end timestamp.
  final Duration? introEnd;

  /// Optional outro start timestamp.
  final Duration? outroStart;

  /// Optional outro end timestamp.
  final Duration? outroEnd;

  /// True for live streams (e.g. IPTV channels) where seeking may be disabled.
  final bool isLive;

  /// True for downloaded offline files on local disk.
  final bool isLocalFile;

  /// Optional full media metadata used to update Continue Watching & Watch History.
  final MediaModel? media;

  /// Builds a source from user input. Returns null unless [url] is a valid http(s) or FTP link.
  ///
  /// FTP is passed directly to libmpv. FTP credentials, if required, must be part of the URL;
  /// use this only with trusted servers because classic FTP does not encrypt credentials.
  static PlaybackSource? tryParse({
    required String url,
    required String title,
    String referer = '',
    String userAgent = '',
  }) {
    final String trimmed = url.trim();
    final Uri? uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https' && uri.scheme != 'ftp')) {
      return null;
    }
    final String cleanReferer = referer.trim();
    final String cleanAgent = userAgent.trim();
    return PlaybackSource(
      url: trimmed,
      title: title,
      headers: <String, String>{
        if (cleanReferer.isNotEmpty) 'Referer': cleanReferer,
        if (cleanAgent.isNotEmpty) 'User-Agent': cleanAgent,
      },
    );
  }
}

/// Public third-party test streams, used to try the player before real providers exist.
/// They can go offline at any time.
const List<PlaybackSource> sampleStreams = <PlaybackSource>[
  PlaybackSource(
    url: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
    title: 'Sample HLS (several qualities)',
  ),
  PlaybackSource(
    url:
        'https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8',
    title: 'Sample HLS (audio and subtitle tracks)',
  ),
  PlaybackSource(
    url: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
    title: 'Sample MP4',
  ),
];
