import 'dart:async';
import 'package:anisere/core/diagnostics/app_log.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/domain/source_models.dart';

/// Unified engine that coordinates multi-provider concurrent search, stream extraction,
/// source deduplication and intelligent quality-based ranking.
class UnifiedProviderEngine {
  UnifiedProviderEngine({
    required this.providers,
    this.concurrency = 4,
    this.timeout = const Duration(seconds: 8),
  });

  final List<SourceProvider> providers;
  final int concurrency;
  final Duration timeout;

  /// Concurrently searches all eligible providers for [media] and returns ranked streams.
  Future<List<SourceStream>> searchAll(MediaModel media) async {
    final List<SourceProvider> eligible = providers
        .where((SourceProvider p) => p.supports(media))
        .toList()
      ..sort((SourceProvider a, SourceProvider b) => a.priority.compareTo(b.priority));

    if (eligible.isEmpty) return const <SourceStream>[];

    final List<SourceStream> collected = <SourceStream>[];
    final Set<String> seenUrls = <String>{};

    // Execute in bounded parallel batches
    for (int i = 0; i < eligible.length; i += concurrency) {
      final List<SourceProvider> batch = eligible.skip(i).take(concurrency).toList();
      final List<Future<List<SourceStream>>> futures = batch.map((SourceProvider provider) async {
        try {
          return await provider.resolve(media).timeout(provider.timeout);
        } catch (e) {
          AppLog.warning('Provider ${provider.name} failed: $e', 'ProviderEngine');
          return const <SourceStream>[];
        }
      }).toList();

      final List<List<SourceStream>> results = await Future.wait(futures);
      for (final List<SourceStream> streams in results) {
        for (final SourceStream s in streams) {
          if (seenUrls.add(s.url)) {
            collected.add(s);
          }
        }
      }
    }

    return rankStreams(collected);
  }

  /// Ranks streams prioritizing direct playable streams, higher resolutions, and known qualities.
  static List<SourceStream> rankStreams(List<SourceStream> streams) {
    final List<SourceStream> copy = List<SourceStream>.of(streams);
    copy.sort((SourceStream a, SourceStream b) {
      // 1. Direct streams preferred over web embed players
      if (a.isEmbed != b.isEmbed) {
        return a.isEmbed ? 1 : -1;
      }

      // 2. Quality comparison
      final int qA = _qualityWeight(a.quality);
      final int qB = _qualityWeight(b.quality);
      if (qA != qB) {
        return qB.compareTo(qA);
      }

      return 0;
    });
    return copy;
  }

  static int _qualityWeight(String? quality) {
    if (quality == null) return 50;
    final String q = quality.toLowerCase();
    if (q.contains('4k') || q.contains('2160')) return 100;
    if (q.contains('1080')) return 80;
    if (q.contains('720')) return 60;
    if (q.contains('480')) return 40;
    return 50;
  }
}
