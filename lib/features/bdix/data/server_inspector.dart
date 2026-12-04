import 'dart:convert';

import 'package:anisere/core/network/browser_headers.dart';
import 'package:anisere/core/network/http_helpers.dart';
import 'package:anisere/features/bdix/data/directory_listing.dart';
import 'package:http/http.dart' as http;

/// A Jellyfin or Emby server found by [detectMediaServer].
class MediaServerInfo {
  const MediaServerInfo({required this.product, required this.name, required this.version});

  /// `Jellyfin` or `Emby`.
  final String product;
  final String name;
  final String version;
}

/// Asks `System/Info/Public` (the same on Jellyfin and Emby, no login needed). Returns null when
/// the address is not a Jellyfin or Emby server. Never throws.
Future<MediaServerInfo?> detectMediaServer(http.Client client, Uri base) async {
  try {
    final String? text = await fetchTextPrefix(
      client,
      base.resolve('System/Info/Public'),
      maxBytes: 16 * 1024,
      headers: const <String, String>{'Accept': 'application/json'},
    ).timeout(const Duration(seconds: 4));
    if (text == null) {
      return null;
    }
    final Object? json = jsonDecode(text);
    if (json is! Map<String, dynamic>) {
      return null;
    }
    final Object? version = json['Version'];
    final Object? name = json['ServerName'];
    if (version is! String || (name is! String && json['Id'] is! String)) {
      return null;
    }
    final Object? productName = json['ProductName'];
    final bool jellyfin = productName is String && productName.toLowerCase().contains('jellyfin');
    return MediaServerInfo(
      product: jellyfin ? 'Jellyfin' : 'Emby',
      name: name is String ? name : '',
      version: version,
    );
  } catch (_) {
    return null;
  }
}

/// What the "Check a server" tool found out about an address.
class ServerReport {
  const ServerReport({required this.kind, required this.lines});

  /// `directory listing`, `Jellyfin`, `Emby`, `web page` or `not reachable`.
  final String kind;
  final List<String> lines;

  String get text => lines.join('\n');
}

final RegExp _title = RegExp(r'<title[^>]*>(.*?)</title>', caseSensitive: false, dotAll: true);
final RegExp _anchors = RegExp(r'<a\s', caseSensitive: false);
final RegExp _scripts = RegExp(r'<script\b', caseSensitive: false);
final RegExp _searchBox = RegExp(
  r'''<input[^>]*(?:type\s*=\s*["']?search|name\s*=\s*["']?(?:q|s|search|query|keyword|keywords)["'\s>])''',
  caseSensitive: false,
);

/// Opens [uri] and says what kind of server it is, so you can see why the app does or does not
/// find media on it. Only reads the home page; it does not search or crawl anything.
Future<ServerReport> inspectServer(http.Client client, Uri uri) async {
  final List<String> lines = <String>['Address: $uri'];
  String? html;
  try {
    html = await fetchTextPrefix(
      client,
      uri,
      maxBytes: 64 * 1024,
      headers: browserHeadersFor(uri),
    ).timeout(const Duration(seconds: 6));
  } catch (_) {
    html = null;
  }

  final MediaServerInfo? media = await detectMediaServer(client, uri);
  if (media != null) {
    lines
      ..add('Type: ${media.product} server')
      ..add('Server name: ${media.name}')
      ..add('Version: ${media.version}')
      ..add('')
      ..add('The app can search this server and play from it (BDIX tab -> Add server).')
      ..add('If it needs a login, enter the user name and password when you add it.');
    return ServerReport(kind: media.product, lines: lines);
  }

  if (html == null) {
    lines
      ..add('Type: not reachable')
      ..add('')
      ..add('The server did not answer with a normal page. Check the address, and that you are on');
    lines.add('the network of the ISP that hosts it (not mobile data).');
    return ServerReport(kind: 'not reachable', lines: lines);
  }

  if (looksLikeDirectoryListing(html)) {
    lines
      ..add('Type: directory listing')
      ..add('')
      ..add('The app can search this server by reading its folders.');
    return ServerReport(kind: 'directory listing', lines: lines);
  }

  final String? title = _title.firstMatch(html)?.group(1)?.replaceAll(RegExp(r'\s+'), ' ').trim();
  final int links = _anchors.allMatches(html).length;
  final int scripts = _scripts.allMatches(html).length;
  final bool searchBox = _searchBox.hasMatch(html);
  lines
    ..add('Type: web page (not a file listing, not Jellyfin or Emby)')
    ..add('Page title: ${title == null || title.isEmpty ? '(none)' : title}')
    ..add('Links on the page: $links')
    ..add('Search box in the page: ${searchBox ? 'yes' : 'no'}')
    ..add('Scripts on the page: $scripts')
    ..add('')
    ..add('Type: custom website. The BDIX crawler can follow same-site category/watch links,')
    ..add('GET search forms, and direct media URLs embedded in static HTML pages.')
    ..add('JavaScript-only sites, POST/API search flows, logins and DRM may still need a dedicated')
    ..add('site adapter; a browser working does not guarantee the app can reproduce its session.');
  return ServerReport(kind: 'web page', lines: lines);
}
