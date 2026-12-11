import 'dart:convert';
import 'dart:io';

import 'package:anisere/features/live_tv/data/live_json_parser.dart';
import 'package:anisere/features/live_tv/data/live_tv_controller.dart';
import 'package:anisere/features/live_tv/domain/live_channel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cleanCategory removes flags and emoji and renames special categories', () {
    expect(cleanCategory('🇧🇩 Bangladeshi'), 'Bangladeshi');
    expect(cleanCategory('🏏 Sports'), 'Sports');
    expect(cleanCategory('☮️ REQUEST'), 'Requested');
    expect(cleanCategory('💟 NEW CHANNEL'), 'New');
    expect(cleanCategory('All'), 'Other');
    expect(cleanCategory('24/7 Live'), '24/7 Live');
    expect(cleanCategory('', fallback: 'X'), 'X');
  });

  test('a channel with several servers becomes one channel per server with the same id', () {
    final List<LiveChannel> channels = parseLiveJson(jsonEncode(<dynamic>[
      <String, dynamic>{
        'id': '1',
        'category': '🇧🇩 Bangladeshi',
        'name': 'BTV HD ',
        'logo': 'https://x/logo.png',
        'servers': <dynamic>[
          <String, dynamic>{'url': 'https://a.example/1.m3u8'},
          <String, dynamic>{
            'url': 'https://b.example/2.m3u8',
            'referer': 'https://ref.example/',
            'user_agent': 'Toffee',
          },
          <String, dynamic>{'url': 'https://a.example/1.m3u8'},
          <String, dynamic>{'url': 'rtmp://c.example/3'},
        ],
      },
    ]));

    expect(channels, hasLength(2));
    expect(channels.map((LiveChannel c) => c.id).toSet(), <String>{'btv hd'});
    expect(channels.first.name, 'BTV HD');
    expect(channels.first.group, 'Bangladeshi');
    expect(channels.first.headers, isEmpty);
    expect(channels[1].headers, <String, String>{'Referer': 'https://ref.example/', 'User-Agent': 'Toffee'});
  });

  test('unpublic channels and channels without a name are skipped', () {
    final List<LiveChannel> channels = parseLiveJson(jsonEncode(<dynamic>[
      <String, dynamic>{
        'name': 'Hidden',
        'visibility': 'unpublic',
        'servers': <dynamic>[<String, dynamic>{'url': 'https://a.example/h.m3u8'}],
      },
      <String, dynamic>{
        'name': '',
        'servers': <dynamic>[<String, dynamic>{'url': 'https://a.example/n.m3u8'}],
      },
      <String, dynamic>{
        'name': 'Shown',
        'url': 'https://a.example/s.m3u8',
      },
    ]));

    expect(channels.map((LiveChannel c) => c.name), <String>['Shown']);
  });

  test('the list shipped with the app parses', () {
    final String body = File('assets/live_tv_seed.json').readAsStringSync();

    final List<LiveChannel> channels = parseLiveJson(body, defaultGroup: 'Other');

    expect(channels.length, greaterThan(100));
    expect(channels.where((LiveChannel c) => c.group == 'Bangladeshi'), isNotEmpty);
    expect(channels.any((LiveChannel c) => c.headers.containsKey('Referer')), isTrue);
  });

  test('the sources have different ids, so new ones can be added', () {
    final Set<String> ids = liveSources.map((LiveSourceDef s) => s.id).toSet();

    expect(ids.length, liveSources.length);
    expect(liveSources.length, greaterThanOrEqualTo(3));
  });

  test('categories of a JSON source are used as they are, M3U ones are grouped', () {
    final LiveSourceDef json = liveSources.firstWhere((LiveSourceDef s) => s.kind == LiveSourceKind.json);
    final LiveSourceDef m3u = liveSources.firstWhere((LiveSourceDef s) => s.kind == LiveSourceKind.m3u);
    const LiveChannel channel =
        LiveChannel(id: 'x', name: 'X', url: 'https://x/x.m3u8', group: 'Kids');
    const LiveChannel indian =
        LiveChannel(id: 'y', name: 'Y', url: 'https://x/y.m3u8', group: 'Indian Bangla');

    expect(liveCategoryFor(json, channel), 'Kids');
    expect(liveCategoryFor(m3u, indian), 'Bangla');
  });
}
