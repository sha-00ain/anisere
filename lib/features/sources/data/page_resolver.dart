import 'dart:async';

import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/network/browser_headers.dart';
import 'package:anisere/core/network/http_helpers.dart';
import 'package:anisere/features/sources/data/stream_extractor.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:http/http.dart' as http;

/// Turns a web page address into direct, playable streams.
///
/// An address that already is a video file is returned as it is. For a page, the HTML is
/// downloaded (first megabyte) and searched for video links. Every stream carries browser-like
/// headers (User-Agent and a Referer) because many servers refuse requests without them.
class PageResolver {
  PageResolver({required this.client, this.maxBytes = 1024 * 1024});

  final http.Client client;
  final int maxBytes;

  /// Extra [headers] win over the browser-like defaults.
  Future<List<SourceStream>> resolve(
    Uri page, {
    Map<String, String> headers = const <String, String>{},
  }) async {
    if (page.scheme != 'http' && page.scheme != 'https') {
      throw const ApiException('Only http(s) links can be opened.');
    }
    final Map<String, String> sent = <String, String>{...browserHeadersFor(page), ...headers};

    if (looksLikeMediaUrl(page)) {
      return <SourceStream>[SourceStream(label: _nameOf(page), url: page.toString(), headers: sent)];
    }

    final String? html;
    try {
      html = await fetchTextPrefix(client, page, maxBytes: maxBytes, headers: sent)
          .timeout(const Duration(seconds: 8));
    } on TimeoutException {
      throw const ApiException('The page took too long to answer.');
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException('The page could not be opened.');
    }
    if (html == null) {
      throw const ApiException('The page could not be opened.');
    }

    final List<Uri> urls = extractStreamUrls(html, page);
    if (urls.isEmpty) {
      throw const ApiException('No video link found on that page.');
    }
    return <SourceStream>[
      for (final Uri url in urls) SourceStream(label: _nameOf(url), url: url.toString(), headers: sent),
    ];
  }

  static String _nameOf(Uri url) {
    final List<String> segments = url.pathSegments.where((String s) => s.isNotEmpty).toList();
    return segments.isEmpty ? url.host : segments.last;
  }
}
