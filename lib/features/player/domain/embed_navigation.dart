import 'package:flutter/foundation.dart';

/// True on the platforms where the app can show an embedded provider page (a WebView: webview_flutter on Android, iOS and macOS, WebView2 on Windows).
bool get embedPlaybackSupported =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.windows;

/// Decides which page loads an embedded player may open inside its WebView.
///
/// Embed pages open pop-up ads and redirect to other sites. Those loads are what turns the
/// player into a blank or white page, so after the player page has loaded, the WebView only
/// follows links that stay on the same site.

/// The "site" of a host: its last two labels (`a.b.vidfast.pro` -> `vidfast.pro`).
String siteOfHost(String host) {
  final List<String> labels = host.toLowerCase().split('.');
  if (labels.length <= 2) {
    return host.toLowerCase();
  }
  return labels.sublist(labels.length - 2).join('.');
}

/// True when the WebView may load [url].
///
/// * Frames inside the page (the actual player) and everything before the first page finished
///   loading (redirects) are always allowed.
/// * After that, a main-frame load must stay on the site of the loaded page.
/// * Only http(s) pages and the inline schemes a player uses are allowed; `intent:`, `market:`
///   and similar app-launch links are blocked.
bool embedNavigationAllowed({
  required String url,
  required bool isMainFrame,
  required bool pageLoaded,
  required String siteHost,
}) {
  final Uri? uri = Uri.tryParse(url);
  if (uri == null) {
    return false;
  }
  final String scheme = uri.scheme.toLowerCase();
  if (scheme == 'about' || scheme == 'blob' || scheme == 'data' || scheme == 'javascript') {
    return true;
  }
  if (scheme != 'http' && scheme != 'https') {
    return false;
  }
  if (!isMainFrame || !pageLoaded || siteHost.isEmpty) {
    return true;
  }
  return siteOfHost(uri.host) == siteOfHost(siteHost);
}
