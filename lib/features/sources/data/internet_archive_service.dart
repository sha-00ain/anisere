import 'package:anisere/core/network/http_helpers.dart';
import 'package:http/http.dart' as http;

/// One search hit on archive.org.
class ArchiveItem {
  const ArchiveItem({required this.identifier, required this.title, this.year});

  final String identifier;
  final String title;
  final int? year;
}

/// One video file inside an archive.org item.
class ArchiveFile {
  const ArchiveFile({required this.name, required this.url});

  final String name;
  final String url;
}

const Map<String, int> _extensionRank = <String, int>{
  'mp4': 0,
  'm4v': 1,
  'webm': 2,
  'mkv': 3,
  'avi': 4,
  'mpeg': 5,
  'mpg': 5,
  'ogv': 6,
};

String _text(Object? value) {
  if (value is String) {
    return value;
  }
  if (value is List<dynamic> && value.isNotEmpty) {
    return value.first.toString();
  }
  return '';
}

/// archive.org search and file listing (movies). Free, no key. Use it for public domain and
/// Creative Commons titles.
class InternetArchiveService {
  InternetArchiveService({required this.client, this.host = 'archive.org'});

  final http.Client client;
  final String host;

  Future<List<ArchiveItem>> search(String title, {int rows = 12}) async {
    final String safe = title.replaceAll('"', ' ').trim();
    if (safe.isEmpty) {
      return const <ArchiveItem>[];
    }
    final Uri uri = Uri.https(host, '/advancedsearch.php', <String, dynamic>{
      'q': 'title:("$safe") AND mediatype:(movies)',
      'fl[]': <String>['identifier', 'title', 'year'],
      'sort[]': 'downloads desc',
      'rows': '$rows',
      'page': '1',
      'output': 'json',
    });
    final Map<String, dynamic> json = await getJson(client, uri);
    final Object? response = json['response'];
    final Object? docs = response is Map<String, dynamic> ? response['docs'] : null;
    if (docs is! List<dynamic>) {
      return const <ArchiveItem>[];
    }
    return <ArchiveItem>[
      for (final dynamic doc in docs)
        if (doc is Map<String, dynamic> && _text(doc['identifier']).isNotEmpty)
          ArchiveItem(
            identifier: _text(doc['identifier']),
            title: _text(doc['title']),
            year: int.tryParse(_text(doc['year'])),
          ),
    ];
  }

  /// Video files of an item. When the same video exists in several formats, the most widely
  /// playable one (mp4 first) is kept.
  Future<List<ArchiveFile>> videoFiles(String identifier) async {
    final Uri uri = Uri.https(host, '/metadata/$identifier');
    final Map<String, dynamic> json = await getJson(client, uri);
    final Object? files = json['files'];
    if (files is! List<dynamic>) {
      return const <ArchiveFile>[];
    }
    final Map<String, ({int rank, String name})> best = <String, ({int rank, String name})>{};
    for (final dynamic file in files) {
      if (file is! Map<String, dynamic>) {
        continue;
      }
      final String name = _text(file['name']);
      final int dot = name.lastIndexOf('.');
      if (dot <= 0) {
        continue;
      }
      final int? rank = _extensionRank[name.substring(dot + 1).toLowerCase()];
      if (rank == null) {
        continue;
      }
      final String base = name.substring(0, dot);
      final ({int rank, String name})? current = best[base];
      if (current == null || rank < current.rank) {
        best[base] = (rank: rank, name: name);
      }
    }
    final List<String> names = <String>[
      for (final ({int rank, String name}) entry in best.values) entry.name,
    ]..sort();
    return <ArchiveFile>[
      for (final String name in names)
        ArchiveFile(
          name: name,
          url: Uri(
            scheme: 'https',
            host: host,
            pathSegments: <String>['download', identifier, ...name.split('/')],
          ).toString(),
        ),
    ];
  }
}
