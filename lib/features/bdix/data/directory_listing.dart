/// One file or folder in an HTTP directory listing page.
class ListingEntry {
  const ListingEntry({required this.name, required this.uri, required this.isDirectory});

  final String name;
  final Uri uri;
  final bool isDirectory;
}

final RegExp _anchor = RegExp(
  r'''<a\s+[^>]*href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>''',
  caseSensitive: false,
);

final RegExp _form = RegExp(r'<form\b([^>]*)>(.*?)</form>', caseSensitive: false, dotAll: true);
final RegExp _input = RegExp(r'<input\b([^>]*)>', caseSensitive: false, dotAll: true);
final RegExp _attribute = RegExp(r'''([\w-]+)\s*=\s*[\"']([^\"']*)[\"']''', caseSensitive: false);
final RegExp _embeddedMedia = RegExp(r'''(?:src|file|url|source)[\"']?\s*[:=]\s*[\"']([^\"']+\.(?:mp4|mkv|avi|mov|webm|m4v|ts|m3u8|mpd|flv|wmv|mpg|mpeg|ogv|3gp)(?:\?[^\"']*)?)[\"']''', caseSensitive: false);
final RegExp _iframe = RegExp(r'''<iframe\b[^>]*src\s*=\s*[\"']([^\"']+)[\"']''', caseSensitive: false);

final RegExp _indexTitle = RegExp(
  r'<(title|h1)[^>]*>\s*(?:Index of|Directory listing(?: for)?|Listing of)',
  caseSensitive: false,
);

const Set<String> _videoExtensions = <String>{
  'mp4', 'mkv', 'avi', 'mov', 'webm', 'm4v', 'ts', 'm3u8', 'mpd', 'flv', 'wmv', 'mpg', 'mpeg', 'ogv', '3gp', //
};

/// True for directory listing pages: "Index of /..." (Apache, nginx, lighttpd, Caddy) and
/// "Directory listing for /..." (Python).
bool looksLikeDirectoryListing(String html) => _indexTitle.hasMatch(html);

bool isVideoFileName(String name) {
  final String clean = name.split(RegExp(r'[?#]')).first;
  final int cleanDot = clean.lastIndexOf('.');
  if (cleanDot < 0 || cleanDot == clean.length - 1) return false;
  return _videoExtensions.contains(clean.substring(cleanDot + 1).toLowerCase());
}

const Set<String> _pageExtensions = <String>{'html', 'htm', 'php', 'asp', 'aspx', 'jsp', 'jspx', 'cgi'};
const Set<String> _staticExtensions = <String>{'jpg', 'jpeg', 'png', 'gif', 'webp', 'svg', 'css', 'js', 'ico', 'woff', 'woff2', 'ttf', 'eot', 'pdf', 'txt', 'json', 'xml', 'zip', 'rar', '7z'};

bool _isPageLink(Uri uri) {
  final String path = uri.path.toLowerCase();
  final int dot = path.lastIndexOf('.');
  if (dot >= 0) {
    final String extension = path.substring(dot + 1);
    if (_pageExtensions.contains(extension)) return true;
    if (_staticExtensions.contains(extension) || _videoExtensions.contains(extension)) return false;
    return false;
  }
  // Search/watch routes commonly use query parameters without a file extension; modern sites
  // also use extensionless routes such as /movie/123 or /watch/episode-id.
  return uri.hasQuery || uri.pathSegments.isNotEmpty || uri.queryParameters.keys.any(
    (String key) => const <String>{'q', 's', 'search', 'query', 'id', 'v', 'watch', 'title'}.contains(key.toLowerCase()),
  );
}

String _decodeEntities(String text) {
  return text
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ');
}

String _visibleText(String html) => _decodeEntities(
      html.replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' '),
    ).trim();

/// Extracts file/folder links, navigable HTML pages, GET search results and embedded media URLs.
/// External pages are ignored; direct external media URLs and iframe player pages are retained.
List<ListingEntry> parseDirectoryListing(String html, Uri directoryUri, {String? searchTerm}) {
  final List<ListingEntry> entries = <ListingEntry>[];
  final Set<String> seen = <String>{};
  for (final RegExpMatch match in _anchor.allMatches(html)) {
    final String href = _decodeEntities(match.group(1)!.trim());
    if (href.isEmpty ||
        href.startsWith('#') ||
        href.startsWith('?') ||
        href.startsWith('mailto:') ||
        href.startsWith('javascript:')) {
      continue;
    }
    final Uri resolved;
    try {
      resolved = directoryUri.resolve(href);
    } on FormatException {
      continue;
    }
    if (resolved.scheme != 'http' && resolved.scheme != 'https') continue;
    final bool sameOrigin = resolved.host == directoryUri.host && resolved.port == directoryUri.port;
    final String lastSegment = resolved.pathSegments.isEmpty ? '' : resolved.pathSegments.last;
    final bool externalMedia = !sameOrigin && isVideoFileName(lastSegment);
    if (!sameOrigin && !externalMedia) continue;
    if (externalMedia) {
      if (seen.add(resolved.toString())) {
        entries.add(ListingEntry(name: lastSegment, uri: resolved, isDirectory: false));
      }
      continue;
    }
    // Only follow links below the current path. Query-driven watch/search pages are allowed
    // when they are same-origin and have a meaningful route parameter.
    final bool belowCurrent = resolved.path.length > directoryUri.path.length &&
        resolved.path.startsWith(directoryUri.path);
    final bool pageLink = !isVideoFileName(resolved.pathSegments.isEmpty ? '' : resolved.pathSegments.last) &&
        _isPageLink(resolved) &&
        resolved.pathSegments.length >= directoryUri.pathSegments.length;
    if ((!belowCurrent && !pageLink) || resolved.hasFragment) continue;
    if (resolved.hasQuery && !_isPageLink(resolved)) continue;
    final List<String> segments =
        resolved.pathSegments.where((String segment) => segment.isNotEmpty).toList();
    final String fallbackName = resolved.queryParameters['title'] ??
        resolved.queryParameters['q'] ?? resolved.queryParameters['id'] ?? resolved.host;
    final String pathName = segments.isEmpty ? fallbackName : segments.last;
    final String label = _visibleText(match.group(2) ?? '');
    final String rawName = label.isEmpty ||
            const <String>{'watch', 'play', 'open', 'view', 'download', 'details'}.contains(label.toLowerCase())
        ? pathName
        : label.replaceAll(RegExp(r'[/\s]+$'), '').trim();
    String name;
    try {
      name = Uri.decodeComponent(rawName);
    } catch (_) {
      name = rawName;
    }
    if (name.isEmpty || !seen.add(resolved.toString())) continue;
    entries.add(
      ListingEntry(
        name: name,
        uri: resolved,
        // HTML/PHP pages are navigable nodes too: crawl their links and embedded media URLs.
        isDirectory: resolved.path.endsWith('/') ||
            (!isVideoFileName(name) && _isPageLink(resolved)),
      ),
    );
  }
  // Video players frequently expose their source in a <video>, <source> or inline JSON
  // attribute rather than an anchor. Recover direct media URLs from the page HTML.
  for (final RegExpMatch mediaMatch in _embeddedMedia.allMatches(html)) {
    final String raw = _decodeEntities(mediaMatch.group(1)!.trim());
    final Uri mediaUri;
    try { mediaUri = directoryUri.resolve(raw); } on FormatException { continue; }
    if ((mediaUri.scheme == 'http' || mediaUri.scheme == 'https') && seen.add(mediaUri.toString())) {
      final List<String> mediaSegments = mediaUri.pathSegments.where((String s) => s.isNotEmpty).toList();
      entries.add(ListingEntry(
        name: mediaSegments.isEmpty ? 'video' : mediaSegments.last,
        uri: mediaUri,
        isDirectory: false,
      ));
    }
  }
  // Some portals use an iframe for the actual player page. Follow its HTTP(S) source as a
  // nested page; its own document may contain a direct stream URL.
  for (final RegExpMatch frameMatch in _iframe.allMatches(html)) {
    final String raw = _decodeEntities(frameMatch.group(1)!.trim());
    final Uri frameUri;
    try { frameUri = directoryUri.resolve(raw); } on FormatException { continue; }
    if ((frameUri.scheme == 'http' || frameUri.scheme == 'https') && seen.add(frameUri.toString())) {
      final List<String> segments = frameUri.pathSegments.where((String s) => s.isNotEmpty).toList();
      entries.add(ListingEntry(name: segments.isEmpty ? frameUri.host : segments.last, uri: frameUri, isDirectory: true));
    }
  }
  // Search forms are common on BDIX portals that render a normal website rather than an
  // Apache-style folder index. Submit the title through the form's own query parameter.
  if (searchTerm != null && searchTerm.trim().isNotEmpty) {
    for (final RegExpMatch formMatch in _form.allMatches(html)) {
      final String formAttrs = formMatch.group(1) ?? '';
      final String body = formMatch.group(2) ?? '';
      final Map<String, String> attrs = <String, String>{
        for (final RegExpMatch m in _attribute.allMatches(formAttrs))
          m.group(1)!.toLowerCase(): _decodeEntities(m.group(2)!),
      };
      final String method = (attrs['method'] ?? 'get').toLowerCase();
      if (method != 'get') continue; // POST forms need a dedicated site adapter.
      final String action = attrs['action'] ?? directoryUri.toString();
      final Uri actionUri;
      try { actionUri = directoryUri.resolve(action); } on FormatException { continue; }
      if ((actionUri.scheme != 'http' && actionUri.scheme != 'https') ||
          actionUri.host != directoryUri.host || actionUri.port != directoryUri.port) continue;
      RegExpMatch? searchInput;
      for (final RegExpMatch inputMatch in _input.allMatches(body)) {
        final Map<String, String> inputAttrs = <String, String>{
          for (final RegExpMatch m in _attribute.allMatches(inputMatch.group(1) ?? ''))
            m.group(1)!.toLowerCase(): _decodeEntities(m.group(2)!),
        };
        final String type = (inputAttrs['type'] ?? '').toLowerCase();
        final String name = inputAttrs['name'] ?? '';
        if (type == 'search' || const <String>{'q', 's', 'search', 'query', 'keyword', 'keywords'}.contains(name.toLowerCase())) {
          searchInput = inputMatch;
          break;
        }
      }
      if (searchInput == null) continue;
      final Map<String, String> inputAttrs = <String, String>{
        for (final RegExpMatch m in _attribute.allMatches(searchInput.group(1) ?? ''))
          m.group(1)!.toLowerCase(): _decodeEntities(m.group(2)!),
      };
      final String field = inputAttrs['name'] ?? 'q';
      final Map<String, String> query = <String, String>{...actionUri.queryParameters, field: searchTerm.trim()};
      final Uri searchUri = actionUri.replace(queryParameters: query);
      final List<String> segments = searchUri.pathSegments.where((String s) => s.isNotEmpty).toList();
      final String label = segments.isEmpty ? 'Search: $searchTerm' : segments.last;
      if (seen.add(searchUri.toString())) {
        entries.add(ListingEntry(name: label, uri: searchUri, isDirectory: true));
      }
    }
  }
  return entries;
}

