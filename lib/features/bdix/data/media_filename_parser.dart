/// Extracted media attributes from a raw filename or directory entry.
class ParsedMediaFilename {
  const ParsedMediaFilename({
    required this.rawName,
    required this.cleanTitle,
    this.season,
    this.episode,
    this.year,
    this.resolution,
    this.isAnime = false,
  });

  final String rawName;
  final String cleanTitle;
  final int? season;
  final int? episode;
  final int? year;
  final String? resolution;
  final bool isAnime;

  bool get isEpisode => episode != null;
}

final RegExp _seasonEpisodePattern = RegExp(
  r'(?:s(\d{1,2})[\s._-]*e(\d{1,3})|(\d{1,2})x(\d{1,3})|season[\s._-]*(\d{1,2})[\s._-]*episode[\s._-]*(\d{1,3}))',
  caseSensitive: false,
);

final RegExp _animeEpisodePattern = RegExp(
  r'(?:\[[^\]]+\]|\b(?:ep|episode)[\s._-]*)(\d{1,4})(?:v\d)?\b',
  caseSensitive: false,
);

final RegExp _resolutionPattern = RegExp(
  r'\b(4k|2160p|1080p|720p|480p|360p)\b',
  caseSensitive: false,
);

final RegExp _yearPattern = RegExp(r'\b(19\d{2}|20\d{2})\b');

final RegExp _animeFansubGroups = RegExp(
  r'^\[(?:SubsPlease|Erai-raws|HorribleSubs|Judas|ASW|EMBER|NanDesuKa|Tsundere|SSA)\]',
  caseSensitive: false,
);

ParsedMediaFilename parseMediaFilename(String filename) {
  final bool isAnimeGroup = _animeFansubGroups.hasMatch(filename.trim());
  int? season;
  int? episode;
  int? year;
  String? resolution;

  final Match? seMatch = _seasonEpisodePattern.firstMatch(filename);
  if (seMatch != null) {
    if (seMatch.group(1) != null && seMatch.group(2) != null) {
      season = int.tryParse(seMatch.group(1)!);
      episode = int.tryParse(seMatch.group(2)!);
    } else if (seMatch.group(3) != null && seMatch.group(4) != null) {
      season = int.tryParse(seMatch.group(3)!);
      episode = int.tryParse(seMatch.group(4)!);
    } else if (seMatch.group(5) != null && seMatch.group(6) != null) {
      season = int.tryParse(seMatch.group(5)!);
      episode = int.tryParse(seMatch.group(6)!);
    }
  }

  if (episode == null) {
    final Match? animeMatch = _animeEpisodePattern.firstMatch(filename);
    if (animeMatch != null && animeMatch.group(1) != null) {
      episode = int.tryParse(animeMatch.group(1)!);
    }
  }

  final Match? resMatch = _resolutionPattern.firstMatch(filename);
  if (resMatch != null) {
    resolution = resMatch.group(1)!.toUpperCase();
  }

  final Match? yearMatch = _yearPattern.firstMatch(filename);
  if (yearMatch != null) {
    year = int.tryParse(yearMatch.group(1)!);
  }

  // Derive clean title by stripping extension and tags
  String clean = filename
      .replaceAll(RegExp(r'\.[a-zA-Z0-9]{2,4}$'), '')
      .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
      .replaceAll(RegExp(r'\([^\)]*\)'), ' ')
      .replaceAll(RegExp(r'[._-]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  return ParsedMediaFilename(
    rawName: filename,
    cleanTitle: clean,
    season: season,
    episode: episode,
    year: year,
    resolution: resolution,
    isAnime: isAnimeGroup || (episode != null && season == null),
  );
}
