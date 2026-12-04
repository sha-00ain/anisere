
import 'package:anisere/features/live_tv/domain/live_channel.dart';
import 'package:http/http.dart' as http;

const String _browserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36';

/// True when the channel's stream answers: a playlist (`.m3u8`) must really start with `#EXTM3U`,
/// anything else (a `.ts` or radio stream) must send some data. Used to hide dead channels.
Future<bool> probeChannel(
  http.Client client,
  LiveChannel channel, {
  Duration timeout = const Duration(seconds: 7),
}) async {
  try {
    final http.Request request = http.Request('GET', Uri.parse(channel.url))
      ..headers.addAll(<String, String>{
        'User-Agent': _browserAgent,
        'Range': 'bytes=0-4095',
        ...channel.headers,
      });
    final http.StreamedResponse response = await client.send(request).timeout(timeout);
    if (response.statusCode >= 400) {
      return false;
    }
    final List<int> head = <int>[];
    // Read only the start of the stream, then stop (this closes the connection).
    await for (final List<int> chunk in response.stream.timeout(timeout)) {
      head.addAll(chunk);
      if (head.length >= 512) {
        break;
      }
    }
    if (head.isEmpty) {
      return false;
    }
    final String contentType = (response.headers['content-type'] ?? '').toLowerCase();
    final bool expectsPlaylist = channel.url.toLowerCase().contains('.m3u8') ||
        contentType.contains('mpegurl');
    if (expectsPlaylist) {
      final String text = String.fromCharCodes(head.take(64)).trimLeft();
      return text.startsWith('#EXTM3U');
    }
    return true;
  } catch (_) {
    return false;
  }
}

/// Probes [channels] with at most [concurrency] requests at once and reports each result.
Future<void> probeChannels(
  http.Client client,
  List<LiveChannel> channels, {
  required void Function(LiveChannel channel, bool alive) onResult,
  bool Function()? shouldStop,
  int concurrency = 10,
}) async {
  int next = 0;
  Future<void> worker() async {
    while (true) {
      if (shouldStop != null && shouldStop()) {
        return;
      }
      if (next >= channels.length) {
        return;
      }
      final LiveChannel channel = channels[next++];
      final bool alive = await probeChannel(client, channel);
      onResult(channel, alive);
    }
  }

  await Future.wait(<Future<void>>[for (int i = 0; i < concurrency; i++) worker()]);
}
