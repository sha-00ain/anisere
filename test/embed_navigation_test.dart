import 'package:anisere/features/player/domain/embed_navigation.dart';
import 'package:flutter_test/flutter_test.dart';

bool _allowed(String url, {bool main = true, bool loaded = true, String site = 'vidfast.pro'}) {
  return embedNavigationAllowed(url: url, isMainFrame: main, pageLoaded: loaded, siteHost: site);
}

void main() {
  test('siteOfHost keeps the last two labels', () {
    expect(siteOfHost('vidfast.pro'), 'vidfast.pro');
    expect(siteOfHost('player.cdn.vidfast.pro'), 'vidfast.pro');
    expect(siteOfHost('VidFast.PRO'), 'vidfast.pro');
  });

  test('redirects before the page has loaded are followed', () {
    expect(_allowed('https://other.example/start', loaded: false), isTrue);
  });

  test('frames inside the page are allowed, whatever their host', () {
    expect(_allowed('https://cdn.example/player.html', main: false), isTrue);
  });

  test('after loading, the main frame stays on the same site', () {
    expect(_allowed('https://vidfast.pro/tv/1/1/1'), isTrue);
    expect(_allowed('https://sub.vidfast.pro/x'), isTrue);
    expect(_allowed('https://ads.example/popup'), isFalse);
  });

  test('app-launch and unknown schemes are blocked, inline schemes are allowed', () {
    expect(_allowed('intent://scan/#Intent;scheme=zxing;end'), isFalse);
    expect(_allowed('market://details?id=x'), isFalse);
    expect(_allowed('about:blank'), isTrue);
    expect(_allowed('blob:https://vidfast.pro/abc'), isTrue);
  });
}
