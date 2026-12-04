import 'dart:convert';

import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/data/page_resolver.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

String _slug(String text) {
  return text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
}

/// Fills a URL template for [media]. Spaces in the template are written as %20. Placeholders: `{title}` (URL-encoded), `{titleSlug}`,
/// `{year}`, `{type}` (movie, series, anime), `{id}`, `{tmdbId}`, `{anilistId}`, `{malId}`.
/// Returns null when a placeholder has no value for this title (for example `{year}` when the
/// year is unknown) or is not a known placeholder.
String? fillTemplate(String template, MediaModel media) {
  final Map<String, String> values = <String, String>{
    'title': Uri.encodeComponent(media.title),
    'titleSlug': _slug(media.title),
    'year': media.year == null ? '' : '${media.year}',
    'type': media.type.name,
    'id': '${media.sourceId}',
    'tmdbId': media.source == MetadataSource.tmdb ? '${media.sourceId}' : '',
    'anilistId': media.source == MetadataSource.anilist ? '${media.sourceId}' : '',
    'malId': media.source == MetadataSource.jikan ? '${media.sourceId}' : '',
  };
  bool missing = false;
  // Spaces typed in the template ("{title} ({year}).mp4") become %20, like the title itself.
  final String prepared = template.trim().replaceAll(' ', '%20');
  final String result = prepared.replaceAllMapped(RegExp(r'\{(\w+)\}'), (Match match) {
    final String value = values[match.group(1)] ?? '';
    if (value.isEmpty) {
      missing = true;
    }
    return value;
  });
  return missing ? null : result;
}

/// A source defined in `assets/custom_sources.json`: direct video file addresses on a server
/// you own or may use (a NAS, your own media server, a CDN). The addresses are built from
/// templates and only kept when the server answers.
class TemplateSourceProvider extends SourceProvider {
  const TemplateSourceProvider({
    required this.id,
    required this.name,
    required this.client,
    required this.urls,
    this.priority = 50,
    this.headers = const <String, String>{},
    this.types = const <MediaType>[],
    this.timeout = const Duration(seconds: 6),
    this.isPage = false,
  });

  @override
  final String id;

  @override
  final String name;

  @override
  final int priority;

  @override
  final Duration timeout;

  final http.Client client;
  final List<String> urls;
  final Map<String, String> headers;

  /// Empty means all types.
  final List<MediaType> types;

  /// True when the addresses are web pages that contain the video link, not video files.
  final bool isPage;

  @override
  bool supports(MediaModel media) => types.isEmpty || types.contains(media.type);

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    final List<String> candidates = <String>{
      for (final String template in urls)
        if (fillTemplate(template, media) case final String url) url,
    }.toList();
    if (isPage) {
      final PageResolver resolver = PageResolver(client: client);
      final List<SourceStream> fromPages = <SourceStream>[];
      for (final String url in candidates) {
        try {
          fromPages.addAll(await resolver.resolve(Uri.parse(url), headers: headers));
        } catch (_) {
          // This page has no video: try the next template.
        }
      }
      return fromPages;
    }
    final List<bool> found = await Future.wait(candidates.map(_exists));
    return <SourceStream>[
      for (int i = 0; i < candidates.length; i++)
        if (found[i]) SourceStream(label: name, url: candidates[i], headers: headers),
    ];
  }

  Future<bool> _exists(String url) async {
    final Uri? uri = Uri.tryParse(url);
    if (uri == null ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https' && uri.scheme != 'ftp')) {
      return false;
    }
    // libmpv opens direct FTP media URLs itself. FTP has no HTTP HEAD operation.
    if (uri.scheme == 'ftp') {
      return true;
    }
    try {
      final http.Response head =
          await client.head(uri, headers: headers).timeout(const Duration(seconds: 4));
      if (head.statusCode >= 200 && head.statusCode < 300) {
        return true;
      }
      if (head.statusCode != 405 && head.statusCode != 501) {
        return false;
      }
      // The server does not allow HEAD: ask for the first byte only.
      final http.Request request = http.Request('GET', uri)
        ..headers.addAll(<String, String>{...headers, 'Range': 'bytes=0-0'});
      final http.StreamedResponse response =
          await client.send(request).timeout(const Duration(seconds: 4));
      final bool ok = response.statusCode == 200 || response.statusCode == 206;
      await response.stream.listen(null).cancel();
      return ok;
    } catch (_) {
      return false;
    }
  }
}

/// Reads `{"sources": [...]}` (or a bare array). Entries without an id or without addresses are
/// skipped.
List<SourceProvider> parseTemplateSources(Object? json, http.Client client) {
  Object? entries = json;
  if (json is Map<String, dynamic>) {
    entries = json['sources'];
  }
  if (entries is! List<dynamic>) {
    return const <SourceProvider>[];
  }
  final List<SourceProvider> result = <SourceProvider>[];
  for (final dynamic entry in entries) {
    if (entry is! Map<String, dynamic>) {
      continue;
    }
    final Object? id = entry['id'];
    final Object? rawUrls = entry['urls'];
    if (id is! String || id.trim().isEmpty || rawUrls is! List<dynamic>) {
      continue;
    }
    final List<String> urls = <String>[
      for (final dynamic url in rawUrls)
        if (url is String && url.trim().isNotEmpty) url.trim(),
    ];
    if (urls.isEmpty) {
      continue;
    }
    final Object? rawHeaders = entry['headers'];
    final Object? rawTypes = entry['types'];
    final Object? name = entry['name'];
    final Object? priority = entry['priority'];
    final Object? timeoutSeconds = entry['timeoutSeconds'];
    result.add(
      TemplateSourceProvider(
        id: id.trim(),
        name: name is String && name.trim().isNotEmpty ? name.trim() : id.trim(),
        client: client,
        urls: urls,
        priority: priority is int ? priority : 50,
        headers: rawHeaders is Map<String, dynamic>
            ? <String, String>{
                for (final MapEntry<String, dynamic> header in rawHeaders.entries)
                  header.key: '${header.value}',
              }
            : const <String, String>{},
        types: rawTypes is List<dynamic>
            ? <MediaType>[
                for (final MediaType type in MediaType.values)
                  if (rawTypes.contains(type.name)) type,
              ]
            : const <MediaType>[],
        timeout: Duration(seconds: timeoutSeconds is int && timeoutSeconds > 0 ? timeoutSeconds : 6),
        isPage: entry['page'] == true,
      ),
    );
  }
  return result;
}

/// Loads `assets/custom_sources.json`. Empty when missing or broken.
Future<List<SourceProvider>> loadCustomSources(http.Client client) async {
  try {
    final String raw = await rootBundle.loadString('assets/custom_sources.json');
    return parseTemplateSources(jsonDecode(raw), client);
  } catch (_) {
    return const <SourceProvider>[];
  }
}
