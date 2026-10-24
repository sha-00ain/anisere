enum TorrentInputKind { magnet, torrentUrl, invalid }

final RegExp _btih = RegExp(
  r'xt=urn:btih:([a-zA-Z0-9]{32}|[a-fA-F0-9]{40})(?=&|$)',
  caseSensitive: false,
);
final RegExp _btmh = RegExp(r'xt=urn:btmh:[a-fA-F0-9]+', caseSensitive: false);

/// True for a magnet link that carries a torrent hash.
bool isValidMagnet(String input) {
  final String text = input.trim();
  if (!text.toLowerCase().startsWith('magnet:?')) {
    return false;
  }
  return _btih.hasMatch(text) || _btmh.hasMatch(text);
}

/// Decides what the user pasted: a magnet link, a link to a .torrent file, or something else.
TorrentInputKind classifyTorrentInput(String raw) {
  final String text = raw.trim();
  if (isValidMagnet(text)) {
    return TorrentInputKind.magnet;
  }
  final Uri? uri = Uri.tryParse(text);
  if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty) {
    return TorrentInputKind.torrentUrl;
  }
  return TorrentInputKind.invalid;
}

/// The display name (`dn`) of a magnet link, if it has one.
String? magnetName(String magnet) {
  try {
    final String? name = Uri.parse(magnet.trim()).queryParameters['dn'];
    if (name == null || name.trim().isEmpty) {
      return null;
    }
    return name.trim();
  } on FormatException {
    return null;
  }
}
