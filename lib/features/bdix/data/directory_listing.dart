/// One file or folder in an HTTP directory listing page.
class ListingEntry {
  const ListingEntry({required this.name, required this.uri, required this.isDirectory});

  final String name;
  final Uri uri;
  final bool isDirectory;
}

final RegExp _anchor = RegExp(
  r'''<a\s+[^>]*href\s*=\s*["']([^"']+)["'][^>]*>''',
  caseSensitive: false,
);

final RegExp _indexTitle = RegExp(
  r'<(title|h1)[^>]*>\s*(?:Index of|Directory listing(?: for)?|Listing of)',
  caseSensitive: false,
);

const Set<String> _videoExtensions = <String>{
  'mp4', 'mkv', 'avi', 'mov', 'webm', 'm4v', 'ts', 'm3u8', 'flv', 'wmv', 'mpg', 'mpeg', //
};

/// True for directory listing pages: "Index of /..." (Apache, nginx, lighttpd, Caddy) and
/// "Directory listing for /..." (Python).
bool looksLikeDirectoryListing(String html) => _indexTitle.hasMatch(html);

bool isVideoFileName(String name) {
  final int dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) {
    return false;
  }
  return _videoExtensions.contains(name.substring(dot + 1).toLowerCase());
}

String _decodeEntities(String text) {
  return text
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');
}

/// Extracts the files and folders directly or deeper below [directoryUri].
/// Sort links, the parent folder and links to other hosts are ignored.
List<ListingEntry> parseDirectoryListing(String html, Uri directoryUri) {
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
    if (resolved.host != directoryUri.host || resolved.port != directoryUri.port) {
      continue;
    }
    if (resolved.path.length <= directoryUri.path.length ||
        !resolved.path.startsWith(directoryUri.path)) {
      continue;
    }
    if (resolved.hasQuery || resolved.hasFragment) {
      continue;
    }
    final List<String> segments =
        resolved.pathSegments.where((String segment) => segment.isNotEmpty).toList();
    if (segments.isEmpty || !seen.add(resolved.toString())) {
      continue;
    }
    entries.add(
      ListingEntry(
        name: segments.last,
        uri: resolved,
        isDirectory: resolved.path.endsWith('/'),
      ),
    );
  }
  return entries;
}
