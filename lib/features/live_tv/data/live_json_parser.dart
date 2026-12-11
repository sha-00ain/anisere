import 'dart:convert';

import 'package:anisere/features/live_tv/data/m3u_parser.dart';
import 'package:anisere/features/live_tv/domain/live_channel.dart';

/// Reads a channel list in the JSON form used by the Priofy data repository:
///
/// ```json
/// [{"id": "1", "category": "🇧🇩 Bangladeshi", "name": "BTV HD", "logo": "https://...",
///   "servers": [{"url": "https://...m3u8", "referer": "https://...", "user_agent": "..."}]}]
/// ```
///
/// A channel with several servers becomes several [LiveChannel]s with the same id, one per
/// server. The player side keeps the first one that works, so a dead server is skipped.
/// Channels marked `visibility: unpublic` are left out, and so are addresses that are not
/// http(s).
List<LiveChannel> parseLiveJson(String body, {String defaultGroup = 'Other'}) {
  final dynamic decoded = jsonDecode(body);
  final List<dynamic> items = decoded is List
      ? decoded
      : (decoded is Map<String, dynamic> ? (decoded['channels'] as List<dynamic>? ?? const <dynamic>[]) : const <dynamic>[]);
  final List<LiveChannel> result = <LiveChannel>[];
  for (final dynamic item in items) {
    if (item is! Map<String, dynamic>) {
      continue;
    }
    if ('${item['visibility'] ?? ''}'.toLowerCase() == 'unpublic') {
      continue;
    }
    final String name = cleanChannelName('${item['name'] ?? ''}');
    if (name.isEmpty) {
      continue;
    }
    final String group = cleanCategory('${item['category'] ?? ''}', fallback: defaultGroup);
    final String? logo = (item['logo'] as String?)?.trim();
    final Set<String> seen = <String>{};
    final List<dynamic> servers = item['servers'] as List<dynamic>? ??
        <dynamic>[
          if (item['url'] != null) <String, dynamic>{'url': item['url']},
        ];
    for (final dynamic server in servers) {
      if (server is! Map<String, dynamic>) {
        continue;
      }
      final String url = '${server['url'] ?? server['stream_link'] ?? ''}'.trim();
      if (!(url.startsWith('http://') || url.startsWith('https://')) || !seen.add(url)) {
        continue;
      }
      final Map<String, String> headers = <String, String>{
        if (_text(server['referer']) != null) 'Referer': _text(server['referer'])!,
        if (_text(server['user_agent']) != null) 'User-Agent': _text(server['user_agent'])!,
      };
      result.add(
        LiveChannel(
          id: name.toLowerCase(),
          name: name,
          url: url,
          logo: (logo == null || logo.isEmpty) ? null : logo,
          group: group,
          headers: Map<String, String>.unmodifiable(headers),
        ),
      );
    }
  }
  return result;
}

String? _text(dynamic value) {
  final String text = '${value ?? ''}'.trim();
  return text.isEmpty ? null : text;
}

/// A category name without the flag or emoji in front ("🇧🇩 Bangladeshi" -> "Bangladeshi").
/// `All` and empty names become [fallback], and `REQUEST` becomes "Requested".
String cleanCategory(String raw, {String fallback = 'Other'}) {
  final String cleaned = raw.replaceFirst(RegExp(r'^[^A-Za-z0-9\u0980-\u09FF]+'), '').trim();
  if (cleaned.isEmpty || cleaned.toLowerCase() == 'all') {
    return fallback;
  }
  if (cleaned.toUpperCase() == 'REQUEST') {
    return 'Requested';
  }
  if (cleaned.toUpperCase() == 'NEW CHANNEL') {
    return 'New';
  }
  return cleaned;
}
