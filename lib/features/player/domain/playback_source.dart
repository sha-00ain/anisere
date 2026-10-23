/// Everything the player needs to start a stream. Online providers, BDIX mirrors and the
/// local torrent proxy (`http://127.0.0.1:port/...`) will all produce one of these.
class PlaybackSource {
  const PlaybackSource({
    required this.url,
    required this.title,
    this.headers = const <String, String>{},
  });

  final String url;
  final String title;

  /// Extra HTTP headers (Referer, User-Agent, ...) sent with every request.
  final Map<String, String> headers;

  /// Builds a source from user input. Returns null when [url] is not a valid http(s) link.
  static PlaybackSource? tryParse({
    required String url,
    required String title,
    String referer = '',
    String userAgent = '',
  }) {
    final String trimmed = url.trim();
    final Uri? uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty || (uri.scheme != 'http' && uri.scheme != 'https')) {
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
