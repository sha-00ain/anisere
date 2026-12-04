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
