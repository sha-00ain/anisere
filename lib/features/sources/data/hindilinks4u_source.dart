
import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/network/browser_headers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:http/http.dart' as http;

/// Direct, best-effort adapter for the HindiLinks4u / Server 3 flow observed in the
/// reference APK. It uses ordinary HTTP requests to the public pages only; it deliberately
/// does not use the APK's third-party Worker or public CORS proxy relays.
class HindiLinks4uSourceProvider extends SourceProvider {
  const HindiLinks4uSourceProvider({required this.client});

  final http.Client client;

  @override
  String get id => 'hindilinks4u-server3';

  @override
  String get name => 'Hindi • Server 3';

  @override
  int get priority => 45;

  @override
  Duration get timeout => const Duration(seconds: 14);

  @override
  bool supports(MediaModel media) =>
      media.source == MetadataSource.tmdb && media.type == MediaType.movie;

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    final Uri searchUri = Uri.https(
      'hindilinks4u.chat',
      '/',
      <String, String>{'s': media.title},
    );
    final String searchHtml = await _getText(searchUri);
    final List<_SearchCard> cards = _searchCards(searchHtml, searchUri)
      ..sort((a, b) => _score(b.title, media).compareTo(_score(a.title, media)));

    if (cards.isEmpty || _score(cards.first.title, media) < 35) {
      return const <SourceStream>[];
    }

    final Uri detailUri = cards.first.url;
    final String detailHtml = await _getText(detailUri);
    final RegExp embedPattern = RegExp(
      r'''(https?://[^"'\s/]+?)/(?:embed-)?([a-z0-9]{10,14})\.html''',
      caseSensitive: false,
    );
    final Set<Uri> embedPages = <Uri>{};
    for (final RegExpMatch match in embedPattern.allMatches(detailHtml)) {
      final String host = match.group(1) ?? '';
      final String code = match.group(2) ?? '';
      final Uri? uri = Uri.tryParse('$host/embed-$code.html');
      if (uri != null && uri.hasAuthority) {
        embedPages.add(uri);
      }
    }

    final List<SourceStream> streams = <SourceStream>[];
    for (final Uri embedPage in embedPages.take(5)) {
      try {
        final String embedHtml = await _getText(embedPage);
        final Uri? manifest = _manifestUrl(embedHtml, embedPage);
        if (manifest != null) {
          streams.add(SourceStream(
            label: 'Hindi • Server 3',
            url: manifest.toString(),
            headers: <String, String>{
              ...browserHeadersFor(embedPage),
              'Referer': embedPage.toString(),
            },
            quality: _qualityFor(detailHtml),
            format: 'HLS',
          ));
        } else {
          streams.add(SourceStream(
            label: 'Hindi • Server 3 (Embed)',
            url: embedPage.toString(),
            headers: browserHeadersFor(embedPage),
            isEmbed: true,
          ));
        }
      } catch (_) {
        // Try the next embed host.
      }
    }
    return streams;
  }

  Future<String> _getText(Uri uri) async {
    if (uri.scheme != 'https' || uri.host.isEmpty) {
      throw const ApiException('The source returned an invalid HTTPS address.');
    }
    final http.Response response = await client.get(
      uri,
      headers: <String, String>{
        ...browserHeadersFor(uri),
        'Accept': 'text/html,application/xhtml+xml,application/vnd.apple.mpegurl,*/*;q=0.8',
      },
    ).timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 400) {
      throw ApiException('Source page returned HTTP ${response.statusCode}.');
    }
    final Uri? finalUri = response.request?.url;
    if (finalUri != null && finalUri.scheme != 'https') {
      throw const ApiException('The source redirected to an insecure page.');
    }
    return response.body;
  }

  List<_SearchCard> _searchCards(String html, Uri searchUri) {
    final RegExp anchorPattern = RegExp(
      r'''<a\b([^>]*?)href\s*=\s*["']([^"']+)["']([^>]*)>(.*?)</a>''',
      caseSensitive: false,
      dotAll: true,
    );
    final Set<String> seen = <String>{};
    final List<_SearchCard> result = <_SearchCard>[];
    for (final RegExpMatch match in anchorPattern.allMatches(html)) {
      final String attributes = '${match.group(1)} ${match.group(3)}';
      final String rawHref = _decodeEntities(match.group(2) ?? '').trim();
      if (rawHref.isEmpty || rawHref.startsWith('#') || rawHref.startsWith('javascript:')) {
        continue;
      }
      final Uri? uri = Uri.tryParse(
        rawHref.startsWith('/') ? searchUri.resolve(rawHref).toString() : rawHref,
      );
      if (uri == null || !uri.hasAuthority || !uri.host.toLowerCase().contains('hindilinks4u')) {
        continue;
      }
      if (uri.path.isEmpty || uri.path == '/' || uri.queryParameters.containsKey('s')) {
        continue;
      }
      final String rawTitle = _attribute(attributes, 'oldtitle') ??
          _attribute(attributes, 'title') ??
          _stripTags(match.group(4) ?? '');
      final String title = _decodeEntities(rawTitle).trim();
      final String key = uri.toString();
      if (title.isEmpty || !seen.add(key)) {
        continue;
      }
      result.add(_SearchCard(uri, title));
    }
    return result;
  }

  Uri? _manifestUrl(String html, Uri embedPage) {
    final RegExp patterns = RegExp(
      r'''file\s*:\s*["']([^"']+\.m3u8[^"']*)["']|["'](https?://[^"']+\.m3u8[^"']*)["']''',
      caseSensitive: false,
    );
    for (final RegExpMatch match in patterns.allMatches(html)) {
      final String raw = (match.group(1) ?? match.group(2) ?? '').replaceAll(r'\/', '/');
      final Uri? uri = Uri.tryParse(raw);
      if (uri != null && uri.scheme == 'https' && uri.hasAuthority) {
        return uri;
      }
    }
    return null;
  }

  int _score(String title, MediaModel media) {
    final String normalized = _normalize(title);
    final String query = _normalize(media.title);
    if (normalized.isEmpty || query.isEmpty) return 0;
    if (normalized == query) return 120;
    if (normalized.startsWith(query)) return 90;
    if (normalized.contains(query)) return 70;
    final List<String> words = query.split(' ').where((String w) => w.length > 1).toList();
    if (words.isEmpty) return 0;
    final int hits = words.where(normalized.contains).length;
    int score = ((hits / words.length) * 50).round();
    if (media.year != null) {
      if (title.contains('${media.year}')) {
        score += 45;
      } else if (RegExp(r'\b(19\d{2}|20\d{2})\b').hasMatch(title)) {
        score -= 30;
      }
    }
    return score;
  }

  String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  String? _attribute(String attributes, String name) {
    final RegExpMatch? match = RegExp(
      "$name\\s*=\\s*[\"']([^\"']+)[\"']",
      caseSensitive: false,
    ).firstMatch(attributes);
    return match?.group(1);
  }

  String _stripTags(String value) =>
      value.replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'\s+'), ' ');

  String _decodeEntities(String value) => value
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');

  String? _qualityFor(String html) {
    final RegExpMatch? match = RegExp(
      r'(1080p|720p|480p|360p|4k)',
      caseSensitive: false,
    ).firstMatch(html);
    return match?.group(1)?.toUpperCase();
  }
}

class _SearchCard {
  const _SearchCard(this.url, this.title);

  final Uri url;
  final String title;
}
