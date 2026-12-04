import 'package:anisere/features/media/domain/media_model.dart';

enum SourceStatus { idle, resolving, ready, failed }

/// One playable address a source found, e.g. a movie file or one episode.
class SourceStream {
  const SourceStream({
    required this.label,
    required this.url,
    this.headers = const <String, String>{},
    this.group,
    this.isEmbed = false,
    this.quality,
    this.format,
    this.subtitles = const <String>[],
    this.audio,
  });

  final String label;
  final String url;

  /// Streams of one source that share a [group] are mirrors of the same video (for example the
  /// same file on two servers). When one fails, the player tries the next mirror before it gives
  /// up on the whole source.
  final String? group;

  /// Extra HTTP headers (Referer, User-Agent, ...) for this address.
  final Map<String, String> headers;

  /// True when the URL points to an embedded player web page rather than a direct media stream.
  final bool isEmbed;

  /// Detected or stated resolution, e.g. '1080p', '720p', '4K'.
  final String? quality;

  /// Detected media container or stream type, e.g. 'HLS', 'MP4', 'MKV'.
  final String? format;

  /// Subtitle URLs associated with this stream.
  final List<String> subtitles;

  /// `sub` or `dub` when the source has both for the same episode, so the player can show a
  /// SUB / DUB switch. Null when there is a single audio.
  final String? audio;
}

/// A place the player can get a title from (BDIX servers, configured providers, your own server...).
///
/// To add a new source: write a class that extends [SourceProvider], then add one line to
/// `sourceProvidersProvider` in `lib/features/sources/application/source_providers.dart`.
/// See docs/ADDING_SOURCES.md.
abstract class SourceProvider {
  const SourceProvider();

  /// Short unique id, e.g. `my-source`.
  String get id;

  /// Name shown on the source button.
  String get name;

  /// Sources with a lower number are tried first.
  int get priority => 100;

  /// True when [resolve] needs no search and no network (it only builds an address, like an
  /// embed page from a TMDB id). Instant sources are opened first, so playback starts at once
  /// instead of waiting for slower sources that have to search a server.
  bool get instant => false;

  /// True for sources that only open a website for the user to browse (a search page). They are
  /// never opened by themselves, never used as a fallback and never remembered as the primary
  /// source: the user picks them by hand.
  bool get manualOnly => false;

  /// How long [resolve] may take before the player moves on to the next source.
  Duration get timeout => const Duration(seconds: 4);

  /// Return false for titles this source can never have (for example a movies-only source).
  bool supports(MediaModel media) => true;

  /// Finds playable streams for [media]. Return an empty list or throw when nothing is found.
  Future<List<SourceStream>> resolve(MediaModel media);
}
