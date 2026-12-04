import 'package:anisere/features/live_tv/domain/live_channel.dart';

/// Turns an M3U playlist into channels.
///
/// Handles the real-world quirks of public IPTV lists:
/// * `#EXTVLCOPT` lines (user agent, referrer) can come before or right after the stream address;
/// * names repeated with a counter, like `T Sports (1) (2) (2)`, are cleaned;
/// * addresses that are not http(s) (like `hls://`) and addresses without a channel line before
///   them are skipped.
List<LiveChannel> parseM3u(String body, {String? defaultGroup}) {
  final List<String> lines = body.split(RegExp(r'\r?\n'));
  final List<LiveChannel> result = <LiveChannel>[];
  String? name;
  String? logo;
  String? group;
  Map<String, String> headers = <String, String>{};
  bool lastIsOpen = false; // a channel was just added and may still get option lines

  void applyOption(String line, Map<String, String> target) {
    const Map<String, String> keys = <String, String>{
      '#EXTVLCOPT:http-user-agent=': 'User-Agent',
      '#EXTVLCOPT:http-referrer=': 'Referer',
      '#EXTVLCOPT:http-referer=': 'Referer',
      '#EXTVLCOPT:http-origin=': 'Origin',
    };
    for (final MapEntry<String, String> entry in keys.entries) {
      if (line.toLowerCase().startsWith(entry.key.toLowerCase())) {
        target[entry.value] = line.substring(entry.key.length).trim();
        return;
      }
    }
  }

  for (final String raw in lines) {
    final String line = raw.trim();
    if (line.isEmpty) {
      continue;
    }
    if (line.startsWith('#EXTVLCOPT:')) {
      if (lastIsOpen && result.isNotEmpty) {
        final Map<String, String> merged = Map<String, String>.of(result.last.headers);
        applyOption(line, merged);
        result[result.length - 1] = result.last.copyWith(headers: Map<String, String>.unmodifiable(merged));
      } else {
        applyOption(line, headers);
      }
    } else if (line.startsWith('#EXTINF:')) {
      final int comma = line.lastIndexOf(',');
      final String rawName = comma >= 0 ? line.substring(comma + 1) : '';
      final String tvgName = RegExp(r'tvg-name="([^"]*)"').firstMatch(line)?.group(1) ?? '';
      name = cleanChannelName(rawName.trim().isEmpty ? tvgName : rawName);
      logo = RegExp(r'tvg-logo="([^"]*)"').firstMatch(line)?.group(1);
      group = RegExp(r'group-title="([^"]*)"').firstMatch(line)?.group(1)?.trim();
      headers = <String, String>{};
      lastIsOpen = false;
    } else if (line.startsWith('http://') || line.startsWith('https://')) {
      final String channelName = name ?? '';
      if (channelName.isNotEmpty) {
        final String groupName = (group == null || group.isEmpty) ? (defaultGroup ?? 'Other') : group;
        result.add(
          LiveChannel(
            id: channelName.toLowerCase(),
            name: channelName,
            url: line,
            logo: (logo == null || logo.isEmpty) ? null : logo,
            group: groupName,
            headers: Map<String, String>.unmodifiable(headers),
          ),
        );
        lastIsOpen = true;
      }
      name = null;
      logo = null;
      group = null;
      headers = <String, String>{};
    } else if (!line.startsWith('#')) {
      // An address in another scheme (hls://, rtmp://): not playable here.
      name = null;
      lastIsOpen = false;
    }
  }
  return result;
}

/// A channel name without the repeated `(2) (2) (2)` counters and extra spaces.
String cleanChannelName(String name) {
  String cleaned = name.replaceAll(RegExp(r'\s+'), ' ').trim();
  cleaned = cleaned.replaceAll(RegExp(r'(\s*\(\d+\))+$'), '').trim();
  return cleaned;
}
