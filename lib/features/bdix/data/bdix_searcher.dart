import 'dart:convert';

import 'package:anisere/features/bdix/data/directory_listing.dart';
import 'package:anisere/features/bdix/data/title_matcher.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:http/http.dart' as http;

class _Budget {
  _Budget(this.left);

  int left;
}

class _Scored {
  const _Scored(this.entry, this.score);

  final ListingEntry entry;
  final double score;
}

/// Finds playable files for a title by reading a server's directory listings.
///
/// Level by level it lists the configured folders, looking for a folder or video file whose
/// name matches the title. Folders with many sub-folders are treated as title lists and are
/// not searched deeper, so big servers cost few requests.
class BdixSearcher {
  BdixSearcher({
    required this.client,
    this.maxRequestsPerServer = 24,
    this.maxDepth = 3,
    this.threshold = 0.75,
    this.maxCategoryFolders = 40,
    this.maxMatchedFolders = 3,
    this.listTimeout = const Duration(seconds: 8),
  });

  final http.Client client;
  final int maxRequestsPerServer;
  final int maxDepth;
  final double threshold;
  final int maxCategoryFolders;
  final int maxMatchedFolders;
  final Duration listTimeout;

  /// Searches [server] for any of [titles] (the first is the main title).
  Future<List<BdixMatch>> search(
    BdixServer server, {
    required List<String> titles,
    int? year,
    int? latencyMs,
  }) async {
    final Map<String, BdixMatch> byUrl = <String, BdixMatch>{};
    final Set<String> seenTitles = <String>{};
    for (final String title in titles.take(3)) {
      final String key = title.trim().toLowerCase();
      if (key.isEmpty || !seenTitles.add(key)) {
        continue;
      }
      final List<BdixMatch> found = await _searchOne(server, title, year, latencyMs);
      for (final BdixMatch match in found) {
        final BdixMatch? existing = byUrl[match.url];
        if (existing == null || match.score > existing.score) {
          byUrl[match.url] = match;
        }
      }
    }
    return byUrl.values.toList();
  }

  Future<List<ListingEntry>> _list(Uri dir, _Budget budget) async {
    if (budget.left <= 0) {
      return const <ListingEntry>[];
    }
    budget.left--;
    try {
      final http.Response response = await client.get(dir).timeout(listTimeout);
      if (response.statusCode != 200) {
        return const <ListingEntry>[];
      }
      return parseDirectoryListing(utf8.decode(response.bodyBytes, allowMalformed: true), dir);
    } catch (_) {
      return const <ListingEntry>[];
    }
  }

  Future<List<ListingEntry>> _collectVideos(Uri dir, int depth, _Budget budget) async {
    final List<ListingEntry> entries = await _list(dir, budget);
    final List<ListingEntry> videos = <ListingEntry>[
      for (final ListingEntry entry in entries)
        if (!entry.isDirectory && isVideoFileName(entry.name)) entry,
    ];
    if (depth > 0) {
      for (final ListingEntry entry in entries) {
        if (entry.isDirectory) {
          videos.addAll(await _collectVideos(entry.uri, depth - 1, budget));
        }
      }
    }
    return videos;
  }

  Future<List<BdixMatch>> _searchOne(
    BdixServer server,
    String title,
    int? year,
    int? latencyMs,
  ) async {
    final _Budget searchBudget = _Budget(maxRequestsPerServer);
    final Set<String> visited = <String>{};
    final List<_Scored> folders = <_Scored>[];
    final List<_Scored> files = <_Scored>[];
    List<Uri> level = <Uri>[
      for (final String path in server.paths) server.baseUri.resolve(path),
    ];

    for (int depth = 0; depth < maxDepth && level.isNotEmpty && searchBudget.left > 0; depth++) {
      final List<Uri> next = <Uri>[];
      for (final Uri dir in level) {
        if (!visited.add(dir.toString())) {
          continue;
        }
        final List<ListingEntry> entries = await _list(dir, searchBudget);
        final List<Uri> subfolders = <Uri>[];
        for (final ListingEntry entry in entries) {
          final double score = matchScore(entry.name, title, year: year);
          if (entry.isDirectory) {
            if (score >= threshold) {
              folders.add(_Scored(entry, score));
            } else {
              subfolders.add(entry.uri);
            }
          } else if (isVideoFileName(entry.name) && score >= threshold) {
            files.add(_Scored(entry, score));
          }
        }
        if (subfolders.length <= maxCategoryFolders) {
          next.addAll(subfolders);
        }
      }
      if (folders.isNotEmpty || files.isNotEmpty) {
        break;
      }
      level = next;
    }

    folders.sort((_Scored a, _Scored b) => b.score.compareTo(a.score));
    final _Budget collectBudget = _Budget(20);
    final List<BdixMatch> results = <BdixMatch>[];
    for (final _Scored folder in folders.take(maxMatchedFolders)) {
      final List<ListingEntry> videos = await _collectVideos(folder.entry.uri, 2, collectBudget);
      for (final ListingEntry video in videos) {
        results.add(_toMatch(server, video, folder.score, latencyMs));
      }
    }
    for (final _Scored file in files.take(10)) {
      results.add(_toMatch(server, file.entry, file.score, latencyMs));
    }
    return results;
  }

  BdixMatch _toMatch(BdixServer server, ListingEntry entry, double score, int? latencyMs) {
    final String label =
        entry.uri.pathSegments.where((String segment) => segment.isNotEmpty).join('/');
    return BdixMatch(
      server: server,
      label: label,
      url: entry.uri.toString(),
      score: score,
      latencyMs: latencyMs,
    );
  }
}
