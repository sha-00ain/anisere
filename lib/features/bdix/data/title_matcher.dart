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

final RegExp _articles = RegExp(r'^(the|a|an)\s+', caseSensitive: false);
final RegExp _yearFolder = RegExp(r'^(?:19|20)\d{2}$');
final RegExp _decadeFolder = RegExp(r'^((?:19|20)\d)0s$', caseSensitive: false);
final RegExp _yearRangeFolder = RegExp(r'^((?:19|20)\d{2})\s*[-\u2013\u2014]\s*((?:19|20)\d{2})$');
final RegExp _letterFolder = RegExp(r'^[A-Za-z0-9]$');
final RegExp _letterRangeFolder = RegExp(r'^([A-Za-z0-9])\s*[-\u2013\u2014]\s*([A-Za-z0-9])$');
final RegExp _numericRangeFolder = RegExp(r'^(\d+)\s*[-\u2013\u2014]\s*(\d+)$');
final RegExp _firstAlnum = RegExp(r'[A-Za-z0-9]');

/// The characters a title may be filed under: its first letter or digit, and the first one after
/// a leading "The", "A" or "An" ("The Matrix" is filed under T or M).
Set<String> _filingChars(String title) {
  final String trimmed = title.trim();
  final Set<String> chars = <String>{};
  final Match? first = _firstAlnum.firstMatch(trimmed);
  if (first != null) {
    chars.add(first.group(0)!.toLowerCase());
  }
  final Match? afterArticle = _firstAlnum.firstMatch(trimmed.replaceFirst(_articles, ''));
  if (afterArticle != null) {
    chars.add(afterArticle.group(0)!.toLowerCase());
  }
  return chars;
}

/// True when [folder] looks like an index bucket (a year, a decade, a letter or a letter range)
/// that can contain [title]. Used to pick the right folder on servers where a folder has
/// hundreds of sub-folders: `1999`, `2010s`, `2010-2019`, `T`, `A-C`, `0-9`.
bool bucketMatches(String folder, String title, {int? year}) {
  final String name = folder.trim();
  if (_yearFolder.hasMatch(name)) {
    return year != null && int.parse(name) == year;
  }
  final Match? decade = _decadeFolder.firstMatch(name);
  if (decade != null) {
    final int start = int.parse('${decade.group(1)}0');
    return year != null && year >= start && year <= start + 9;
  }
  final Match? yearRange = _yearRangeFolder.firstMatch(name);
  if (yearRange != null) {
    final int from = int.parse(yearRange.group(1)!);
    final int to = int.parse(yearRange.group(2)!);
    return year != null && year >= from && year <= to;
  }
  final Set<String> chars = _filingChars(title);
  if (_letterFolder.hasMatch(name)) {
    return chars.contains(name.toLowerCase());
  }
  final Match? range = _letterRangeFolder.firstMatch(name);
  if (range != null) {
    final String low = range.group(1)!.toLowerCase();
    final String high = range.group(2)!.toLowerCase();
    return chars.any((String c) => c.compareTo(low) >= 0 && c.compareTo(high) <= 0);
  }
  final Match? numericRange = _numericRangeFolder.firstMatch(name);
  if (numericRange != null) {
    final int low = int.parse(numericRange.group(1)!);
    final int high = int.parse(numericRange.group(2)!);
    final Match? firstNumber = RegExp(r'\d+').firstMatch(title);
    final int? leadingNumber = firstNumber == null ? null : int.tryParse(firstNumber.group(0)!);
    return (year != null && year >= low && year <= high) ||
        (leadingNumber != null && leadingNumber >= low && leadingNumber <= high);
  }
  return false;
}
