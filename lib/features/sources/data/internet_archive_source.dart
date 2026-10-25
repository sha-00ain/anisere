import 'package:anisere/core/utils/natural_compare.dart';
import 'package:anisere/features/bdix/data/title_matcher.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/data/internet_archive_service.dart';
import 'package:anisere/features/sources/domain/source_models.dart';

class _Hit {
  const _Hit(this.item, this.score);

  final ArchiveItem item;
  final double score;
}

/// Public domain and Creative Commons videos from archive.org.
class InternetArchiveSourceProvider extends SourceProvider {
  const InternetArchiveSourceProvider({required this.service});

  final InternetArchiveService service;

  @override
  String get id => 'internet-archive';

  @override
  String get name => 'Internet Archive';

  @override
  int get priority => 20;

  // Two requests (search, then files), so it gets more time than the default.
  @override
  Duration get timeout => const Duration(seconds: 8);

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    final List<String> titles = <String>[media.title, ...media.altTitles.take(1)];
    final Map<String, _Hit> hits = <String, _Hit>{};
    for (final String title in titles) {
      final List<ArchiveItem> items = await service.search(title);
      for (final ArchiveItem item in items) {
        double score = matchScore(item.title, title, year: media.year);
        final int? year = item.year;
        if (year != null && media.year != null && year != media.year) {
          score -= 0.3;
        }
        if (score >= 0.75) {
          final _Hit? existing = hits[item.identifier];
          if (existing == null || score > existing.score) {
            hits[item.identifier] = _Hit(item, score);
          }
        }
      }
      if (hits.isNotEmpty) {
        break;
      }
    }

    final List<_Hit> best = hits.values.toList()
      ..sort((_Hit a, _Hit b) => b.score.compareTo(a.score));
    final List<SourceStream> streams = <SourceStream>[];
    for (final _Hit hit in best.take(3)) {
      final List<ArchiveFile> files = await service.videoFiles(hit.item.identifier);
      final List<ArchiveFile> sorted = files.toList()
        ..sort((ArchiveFile a, ArchiveFile b) => naturalCompare(a.name, b.name));
      for (final ArchiveFile file in sorted) {
        streams.add(
          SourceStream(
            label: sorted.length > 1 ? '${hit.item.title} • ${file.name}' : hit.item.title,
            url: file.url,
          ),
        );
      }
    }
    return streams.take(60).toList();
  }
}
