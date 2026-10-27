/// Finds direct video addresses (.mp4, .m3u8, .mkv, ...) in the HTML or JavaScript of a page.
///
/// It looks at `<video src>` and `<source src>` tags, and at every quoted address that ends in a
/// video extension (links, `data-src`, `file: "..."` in scripts, JSON). Relative addresses are
/// made absolute with [base]. The best format comes first: m3u8, then mp4, webm, mov/m4v, mkv,
/// avi/flv.

final RegExp _quoted = RegExp(
  r'''["']([^"'\s<>]+?\.(?:mp4|m3u8|mkv|avi|flv|webm|mov|m4v)(?:\?[^"'\s<>]*)?)["']''',
  caseSensitive: false,
);

final RegExp _tagSrc = RegExp(
  r'''<(?:video|source)\b[^>]*?\bsrc\s*=\s*["']([^"']+)["']''',
  caseSensitive: false,
);

const Map<String, int> _rankByExtension = <String, int>{
  'm3u8': 0,
  'mp4': 1,
  'webm': 2,
  'mov': 3,
  'm4v': 3,
  'mkv': 4,
  'avi': 5,
  'flv': 5,
};

const Set<String> mediaExtensions = <String>{
  'mp4', 'm3u8', 'mkv', 'avi', 'flv', 'webm', 'mov', 'm4v', //
};

/// True when the address itself ends in a video extension (so it needs no page parsing).
bool looksLikeMediaUrl(Uri uri) {
  final String path = uri.path.toLowerCase();
  final int dot = path.lastIndexOf('.');
  return dot >= 0 && mediaExtensions.contains(path.substring(dot + 1));
}

int _rank(Uri uri) {
  final String path = uri.path.toLowerCase();
  final int dot = path.lastIndexOf('.');
  final String extension = dot >= 0 ? path.substring(dot + 1) : '';
  return _rankByExtension[extension] ?? 6;
}

/// Direct video addresses found in [html], best first. Empty when there are none.
List<Uri> extractStreamUrls(String html, Uri base) {
  // JSON escapes slashes ("http:\/\/host\/a.mp4") and HTML escapes "&" in attributes.
  final String text = html.replaceAll(r'\/', '/').replaceAll('&amp;', '&');
  final List<String> candidates = <String>[
    for (final RegExpMatch match in _tagSrc.allMatches(text)) match.group(1)!,
    for (final RegExpMatch match in _quoted.allMatches(text)) match.group(1)!,
  ];

  final Set<String> seen = <String>{};
  final List<Uri> found = <Uri>[];
  for (final String candidate in candidates) {
    final Uri resolved;
    try {
      resolved = base.resolve(candidate.trim());
    } on FormatException {
      continue;
    }
    if ((resolved.scheme != 'http' && resolved.scheme != 'https') || resolved.host.isEmpty) {
      continue;
    }
    if (seen.add(resolved.toString())) {
      found.add(resolved);
    }
  }

  // Best format first; the original order decides between equal formats.
  final List<int> order = List<int>.generate(found.length, (int i) => i)
    ..sort((int a, int b) {
      final int byRank = _rank(found[a]).compareTo(_rank(found[b]));
      return byRank != 0 ? byRank : a.compareTo(b);
    });
  return <Uri>[for (final int index in order) found[index]];
}
