import 'dart:async';

import 'package:anisere/features/player/domain/embed_navigation.dart';
import 'package:anisere/features/player/domain/embed_scripts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// One embedded provider page in its own WebView, with the checks that tell whether it works.
///
/// The host can load a page BEFORE any screen shows it (see [EmbedPageCache]), so pressing Watch
/// opens a player that is already loaded. While no view is attached the page is kept silent
/// (no autoplay); when a view attaches, playback is allowed and started.
class EmbedPageHost extends ChangeNotifier {
  EmbedPageHost(this.url) {
    controller = _buildController();
    _load();
  }

  static const Duration _loadTimeout = Duration(seconds: 25);
  static const Duration _checkDelay = Duration(seconds: 10);

  final String url;
  late final WebViewController controller;

  int progress = 0;
  bool _pageLoaded = false;
  bool _failed = false;
  bool _checkedOk = false;
  bool _disposed = false;
  bool _attached = false;
  String _siteHost = '';
  Timer? _watchdog;
  Timer? _checkTimer;

  VoidCallback? _onFailed;
  VoidCallback? _onLoaded;
  void Function(Widget view, VoidCallback hide)? _onShowFullscreen;
  VoidCallback? _onHideFullscreen;

  WebViewController _buildController() {
    final WebViewController c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int value) {
            progress = value;
            _notify();
          },
          onPageStarted: _onPageStarted,
          onPageFinished: _onPageFinished,
          onWebResourceError: _onWebResourceError,
          onNavigationRequest: _onNavigationRequest,
        ),
      );
    final Object platform = c.platform;
    if (platform is AndroidWebViewController) {
      // No sound before a view is attached; attach() allows playback.
      unawaited(platform.setMediaPlaybackRequiresUserGesture(true));
      unawaited(
        platform.setCustomWidgetCallbacks(
          onShowCustomWidget: (Widget view, VoidCallback hide) => _onShowFullscreen?.call(view, hide),
          onHideCustomWidget: () => _onHideFullscreen?.call(),
        ),
      );
    }
    return c;
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _load() {
    _watchdog?.cancel();
    _checkTimer?.cancel();
    _failed = false;
    _pageLoaded = false;
    _checkedOk = false;
    progress = 0;
    _siteHost = Uri.tryParse(url)?.host ?? '';
    _watchdog = Timer(_loadTimeout, _fail);
    unawaited(controller.loadRequest(Uri.parse(url)));
    _notify();
  }

  /// Loads the page again.
  void reload() {
    if (!_disposed) {
      _load();
    }
  }

  /// A view shows this host: allow playback, start the video and report the state so far.
  void attach({
    required VoidCallback onFailed,
    required VoidCallback onLoaded,
    required void Function(Widget view, VoidCallback hide) onShowFullscreen,
    required VoidCallback onHideFullscreen,
  }) {
    _onFailed = onFailed;
    _onLoaded = onLoaded;
    _onShowFullscreen = onShowFullscreen;
    _onHideFullscreen = onHideFullscreen;
    _attached = true;
    final Object platform = controller.platform;
    if (platform is AndroidWebViewController) {
      unawaited(platform.setMediaPlaybackRequiresUserGesture(false));
    }
    if (_failed) {
      scheduleMicrotask(() => _onFailed?.call());
    } else if (_pageLoaded) {
      _runScript(embedAutoplayScript);
      if (_checkedOk) {
        scheduleMicrotask(() => _onLoaded?.call());
      }
    }
  }

  void detach() {
    _attached = false;
    _onFailed = null;
    _onLoaded = null;
    _onShowFullscreen = null;
    _onHideFullscreen = null;
  }

  void _runScript(String script) {
    unawaited(controller.runJavaScript(script).catchError((Object error) {}));
  }

  void _onPageStarted(String pageUrl) {
    if (_disposed || pageUrl == 'about:blank') {
      return;
    }
    progress = 0;
    _notify();
    _runScript(embedPageStartScript);
  }

  void _onPageFinished(String pageUrl) {
    if (_disposed || pageUrl == 'about:blank' || _failed) {
      return;
    }
    _pageLoaded = true;
    _watchdog?.cancel();
    final String host = Uri.tryParse(pageUrl)?.host ?? '';
    if (host.isNotEmpty) {
      _siteHost = host;
    }
    progress = 100;
    _notify();
    if (_attached) {
      _runScript(embedAutoplayScript);
    }
    _checkTimer?.cancel();
    _checkTimer = Timer(_checkDelay, _checkPage);
  }

  Future<void> _checkPage() async {
    if (_disposed || _failed) {
      return;
    }
    bool bad = false;
    try {
      final Object result = await controller.runJavaScriptReturningResult(embedCheckScript);
      bad = result.toString().contains('bad');
    } catch (_) {
      // The page could not be asked. It did load, so keep it.
    }
    if (_disposed || _failed) {
      return;
    }
    if (bad) {
      _fail();
    } else {
      _checkedOk = true;
      _onLoaded?.call();
    }
  }

  void _onWebResourceError(WebResourceError error) {
    if (error.isForMainFrame != true || error.description.contains('ERR_ABORTED')) {
      return;
    }
    _fail();
  }

  NavigationDecision _onNavigationRequest(NavigationRequest request) {
    final bool allowed = embedNavigationAllowed(
      url: request.url,
      isMainFrame: request.isMainFrame,
      pageLoaded: _pageLoaded,
      siteHost: _siteHost,
    );
    return allowed ? NavigationDecision.navigate : NavigationDecision.prevent;
  }

  void _fail() {
    if (_failed || _disposed) {
      return;
    }
    _failed = true;
    _watchdog?.cancel();
    _checkTimer?.cancel();
    _onFailed?.call();
  }

  /// Stops the page (and its sound) and frees the timers.
  @override
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _watchdog?.cancel();
    _checkTimer?.cancel();
    detach();
    unawaited(controller.loadRequest(Uri.parse('about:blank')).catchError((Object error) {}));
    super.dispose();
  }
}

/// Holds ONE page that was loaded ahead of time (when a title opened). A view that needs the same
/// address takes it; anything else is dropped after a few minutes to free memory.
class EmbedPageCache {
  EmbedPageCache._();

  static final EmbedPageCache instance = EmbedPageCache._();

  static const Duration _keepFor = Duration(minutes: 4);

  EmbedPageHost? _host;
  Timer? _expiry;

  /// Starts loading [url] in the background (Android, iOS, macOS only).
  void preload(String url) {
    if (!embedPlaybackSupported || defaultTargetPlatform == TargetPlatform.windows) {
      return;
    }
    if (_host?.url == url) {
      _restartExpiry();
      return;
    }
    _drop();
    _host = EmbedPageHost(url);
    _restartExpiry();
  }

  /// The preloaded host for [url], handed over to the caller (who must dispose it), or null.
  EmbedPageHost? take(String url) {
    final EmbedPageHost? host = _host;
    if (host == null || host.url != url) {
      return null;
    }
    _expiry?.cancel();
    _host = null;
    return host;
  }

  void _restartExpiry() {
    _expiry?.cancel();
    _expiry = Timer(_keepFor, _drop);
  }

  void _drop() {
    _expiry?.cancel();
    _host?.dispose();
    _host = null;
  }
}
