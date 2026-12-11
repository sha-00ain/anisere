/// The title of a show without the "Episode 3" text the app adds when an episode is opened.
String baseTitle(String title) {
  return title.replaceAll(RegExp(r'\s*[-•]?\s*Episode\s*\d+\s*$', caseSensitive: false), '').trim();
}

/// The audio a file name announces: `dual` (dual or multi audio), `hindi`, `bangla`, `english`
/// or null when it says nothing. Used to offer an audio choice for several files of one title.
String? detectAudio(String fileName) {
  final String name = fileName.toLowerCase();
  if (RegExp(r'dual[ ._-]*audio|multi[ ._-]*audio|\bdual\b|\bmulti\b').hasMatch(name)) {
    return 'dual';
  }
  if (RegExp(r'\bhindi\b|\bhin\b').hasMatch(name)) {
    return 'hindi';
  }
  if (RegExp(r'\bbangla\b|\bbengali\b|\bben\b').hasMatch(name)) {
    return 'bangla';
  }
  if (RegExp(r'\benglish\b|\beng\b').hasMatch(name)) {
    return 'english';
  }
  return null;
}

final RegExp _seasonWords = RegExp(
  r'\b(?:season\s*\d+|\d+(?:st|nd|rd|th)\s+season|part\s*\d+|cour\s*\d+)\b',
  caseSensitive: false,
);

/// The names to search a file server for: the title, the same without season words ("Part 2"),
/// the part before a subtitle (`:` or ` - `), and the other names of the title. Folders are named
/// by one of them, so trying all of them finds titles whose English and Japanese names differ.
List<String> searchTitles(String title, List<String> otherNames) {
  final List<String> names = <String>[];
  final Set<String> seen = <String>{};
  void add(String value) {
    final String cleaned = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.length >= 2 && seen.add(cleaned.toLowerCase())) {
      names.add(cleaned);
    }
  }

  final List<String> bases = <String>[baseTitle(title), ...otherNames.map(baseTitle)];
  for (final String base in bases) {
    add(base);
  }
  for (final String base in bases) {
    final String noSeason = base.replaceAll(_seasonWords, ' ');
    add(noSeason);
    final String beforeSubtitle = noSeason.split(RegExp(r':| - ')).first;
    add(beforeSubtitle);
  }
  return names.take(8).toList();
}
