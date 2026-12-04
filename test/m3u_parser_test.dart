import 'package:anisere/features/live_tv/data/live_tv_controller.dart';
import 'package:anisere/features/live_tv/data/m3u_parser.dart';
import 'package:anisere/features/live_tv/domain/live_channel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cleanChannelName removes repeated counters and extra spaces', () {
    expect(cleanChannelName('T Sports HD (4) (4) (4)'), 'T Sports HD');
    expect(cleanChannelName('  Ekushey   TV '), 'Ekushey TV');
    expect(cleanChannelName('Sony (HD)'), 'Sony (HD)');
  });

  test('parses channels, logos and groups', () {
    final List<LiveChannel> channels = parseM3u(
      '#EXTM3U\n'
      '#EXTINF:-1 tvg-logo="https://x/logo.png" group-title="News",Jamuna TV\n'
      'https://a.example/jamuna/index.m3u8\n',
      defaultGroup: 'Bangladesh',
    );

    expect(channels, hasLength(1));
    expect(channels.single.name, 'Jamuna TV');
    expect(channels.single.logo, 'https://x/logo.png');
    expect(channels.single.group, 'News');
    expect(channels.single.url, 'https://a.example/jamuna/index.m3u8');
    expect(channels.single.id, 'jamuna tv');
  });

  test('a user agent line after the address belongs to that channel', () {
    final List<LiveChannel> channels = parseM3u(
      '#EXTINF:-1 group-title="X",One\n'
      'https://a.example/one.m3u8\n'
      '#EXTVLCOPT:http-user-agent=Toffee\n'
      '#EXTINF:-1 group-title="X",Two\n'
      'https://a.example/two.m3u8\n',
    );

    expect(channels[0].headers['User-Agent'], 'Toffee');
    expect(channels[1].headers, isEmpty);
  });

  test('a user agent line before the address belongs to the next channel', () {
    final List<LiveChannel> channels = parseM3u(
      '#EXTINF:-1,One\n'
      '#EXTVLCOPT:http-user-agent=Agent\n'
      'https://a.example/one.m3u8\n',
    );

    expect(channels.single.headers['User-Agent'], 'Agent');
  });

  test('skips hls:// links and addresses without a channel line', () {
    final List<LiveChannel> channels = parseM3u(
      '#EXTINF:-1,TNT\n'
      'hls://103.205.133.70/TntSports1HD/index.m3u8\n'
      'https://orphan.example/index.m3u8\n'
      '#EXTINF:-1,Good\n'
      'https://good.example/index.m3u8\n',
    );

    expect(channels.map((LiveChannel c) => c.name), <String>['Good']);
  });

  test('liveCategoryOf groups channels for the chips', () {
    LiveChannel channel(String name, String group) =>
        LiveChannel(id: name, name: name, url: 'https://x/$name', group: group);

    expect(liveCategoryOf(channel('T Sports', 'Sports')), 'Sports');
    expect(liveCategoryOf(channel('X', 'Indian Bangla')), 'Bangla');
    expect(liveCategoryOf(channel('X', '[LIVE] BDIX')), 'BDIX');
    expect(liveCategoryOf(channel('X', 'Unknown')), 'Other');
  });
}
