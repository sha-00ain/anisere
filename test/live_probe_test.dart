import 'package:anisere/features/live_tv/data/live_probe.dart';
import 'package:anisere/features/live_tv/domain/live_channel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

LiveChannel _channel(String url) => LiveChannel(id: url, name: 'x', url: url);

void main() {
  test('a playlist that starts with #EXTM3U is alive', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('#EXTM3U\n#EXT-X-VERSION:3\n', 200);
    });

    expect(await probeChannel(client, _channel('https://a.example/x.m3u8')), isTrue);
  });

  test('an HTML page where a playlist should be is dead', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('<html>blocked</html>', 200);
    });

    expect(await probeChannel(client, _channel('https://a.example/x.m3u8')), isFalse);
  });

  test('an error status is dead', () async {
    final MockClient client = MockClient((http.Request request) async => http.Response('no', 404));

    expect(await probeChannel(client, _channel('https://a.example/x.m3u8')), isFalse);
  });

  test('a stream that sends data is alive, an empty one is dead', () async {
    final MockClient data = MockClient((http.Request request) async => http.Response('abcdef', 200));
    final MockClient empty = MockClient((http.Request request) async => http.Response('', 200));

    expect(await probeChannel(data, _channel('https://a.example/live.ts')), isTrue);
    expect(await probeChannel(empty, _channel('https://a.example/live.ts')), isFalse);
  });

  test('the channel headers are sent', () async {
    String? agent;
    final MockClient client = MockClient((http.Request request) async {
      agent = request.headers['User-Agent'];
      return http.Response('#EXTM3U', 200);
    });

    await probeChannel(
      client,
      const LiveChannel(
        id: 'x',
        name: 'x',
        url: 'https://a.example/x.m3u8',
        headers: <String, String>{'User-Agent': 'Toffee'},
      ),
    );

    expect(agent, 'Toffee');
  });

  test('probeChannels reports every channel', () async {
    final MockClient client = MockClient((http.Request request) async {
      return request.url.path.contains('good') ? http.Response('#EXTM3U', 200) : http.Response('', 500);
    });
    final Map<String, bool> results = <String, bool>{};

    await probeChannels(
      client,
      <LiveChannel>[
        _channel('https://a.example/good1.m3u8'),
        _channel('https://a.example/bad.m3u8'),
        _channel('https://a.example/good2.m3u8'),
      ],
      concurrency: 2,
      onResult: (LiveChannel channel, bool alive) => results[channel.url] = alive,
    );

    expect(results.values.where((bool alive) => alive), hasLength(2));
    expect(results['https://a.example/bad.m3u8'], isFalse);
  });
}
