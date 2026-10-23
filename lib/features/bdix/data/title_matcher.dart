const Set<String> _noise = <String>{
  'bluray', 'brrip', 'bdrip', 'webrip', 'webdl', 'web', 'dl', 'hdrip', 'dvdrip', 'hdtv', //
  'x264', 'x265', 'h264', 'h265', 'hevc', 'aac', 'ac3', 'dts', 'dual', 'audio', 'hindi', //
  'english', 'bangla', 'dubbed', 'subbed', 'sub', 'subs', 'eng', 'multi', 'remux', 'proper', //
  'extended', 'uncut', 'repack', '10bit', 'hdr', 'amzn', 'nf', 'hd', 'uhd', '4k', //
};

final RegExp _videoExtension = RegExp(r'\.(mp4|mkv|avi|mov|webm|m4v|ts|wmv|flv|mpg|mpeg)$');
final RegExp _bracketed = RegExp(r'[\[\(][^\]\)]*[\]\)]');
final RegExp _separators = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
final RegExp _yearToken = RegExp(r'^(19|20)\d{2}$');
final RegExp _resolutionToken = RegExp(r'^\d{3,4}p$');
final RegExp _yearInText = RegExp(r'(?<!\d)(19|20)\d{2}(?!\d)');

/// Lower-cases, drops file extensions and bracketed tags like "(2020)" or "[1080p]".
String normalizeTitle(String input) {
  String text = input.toLowerCase();
  text = text.replaceAll(_videoExtension, '');
  text = text.replaceAll(_bracketed, ' ');
  text = text.replaceAll(_separators, ' ');
  return text.trim();
}

Set<String> _tokens(String input) {
  return normalizeTitle(input).split(' ').where((String token) => token.isNotEmpty).toSet();
}

bool _isNoise(String token) {
  return _noise.contains(token) || _yearToken.hasMatch(token) || _resolutionToken.hasMatch(token);
}

int? _lastYear(String text) {
  final Iterable<RegExpMatch> matches = _yearInText.allMatches(text);
  if (matches.isEmpty) {
    return null;
  }
  return int.tryParse(matches.last.group(0)!);
}

/// Scores how well a folder or file name [candidate] matches [title] (0 to 1).
/// Every word of the title must appear in the name. Extra words and a wrong year lower the score.
double matchScore(String candidate, String title, {int? year}) {
  final Set<String> wanted = _tokens(title);
  final Set<String> have = _tokens(candidate);
  if (wanted.isEmpty || have.isEmpty) {
    return 0;
  }
  final int hits = wanted.where(have.contains).length;
  final double recall = hits / wanted.length;
  if (recall < 1) {
    return recall * 0.7;
  }
  final Set<String> extra = have.difference(wanted)..removeWhere(_isNoise);
  double score = 1.0 - 0.12 * extra.length;
  if (score < 0.6) {
    score = 0.6;
  }
  final int? candidateYear = _lastYear(candidate);
  if (year != null && candidateYear != null && !wanted.contains('$candidateYear')) {
    if (candidateYear != year) {
      score -= 0.3;
    }
  }
  return score.clamp(0.0, 1.0).toDouble();
}
