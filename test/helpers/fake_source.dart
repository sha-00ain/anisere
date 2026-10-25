import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/domain/source_models.dart';

const MediaModel demoMedia = MediaModel(
  source: MetadataSource.tmdb,
  type: MediaType.movie,
  sourceId: 603,
  title: 'The Matrix',
  year: 1999,
);

SourceStream fakeStream(String url) => SourceStream(label: url, url: url);

/// A source whose result is decided by the test.
class FakeSource extends SourceProvider {
  FakeSource(
    this.id, {
    this.priority = 100,
    this.streams = const <SourceStream>[],
    this.error,
    this.delay = Duration.zero,
    this.timeout = const Duration(seconds: 2),
    this.supported = true,
  });

  @override
  final String id;

  @override
  final int priority;

  @override
  final Duration timeout;

  final List<SourceStream> streams;
  final Object? error;
  final Duration delay;
  final bool supported;

  /// How many times [resolve] was called.
  int calls = 0;

  @override
  String get name => id;

  @override
  bool supports(MediaModel media) => supported;

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    calls++;
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    final Object? failure = error;
    if (failure != null) {
      throw failure;
    }
    return streams;
  }
}
