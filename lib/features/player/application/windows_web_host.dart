import 'dart:async';

import 'package:anisere/core/diagnostics/app_log.dart';
import 'package:anisere/features/player/domain/embed_scripts.dart';
import 'package:flutter/material.dart';
import 'package:webview_windows/webview_windows.dart';

/// The one WebView2 view of the Windows app. It is created once and NEVER disposed: disposing a
/// WebView2 controller while its view is still on screen can close the whole app, which is what
/// happened when going back from the player. Leaving the player loads a blank page instead.
///
/// Because it lives for the whole run, a page can also be loaded ahead of time ([preload]).
class WindowsWebHost extends ChangeNotifier {
  WindowsWebHost._();

  static final WindowsWebHost instance = WindowsWebHost._();

  static const Duration _loadTimeout = Duration(seconds: 25);
  static const Duration _checkDelay = Duration(seconds: 10);

  final WebviewController controller = WebviewController();

  Future<void>? _initFuture;
  bool ready = false;
  bool initFailed = false;
  String? _url;
  bool _pageLoaded = false;
  bool _failed = false;
  bool _checkedOk = false;
  bool _attached = false;
  Timer? _watchdog;
  Timer? _checkTimer;
  VoidCallback? _onFailed;
  VoidCallback? _onLoaded;

  /// Starts WebView2 (takes a moment the first time).
  Future<void> ensureInit() => _initFuture ??= _init();

  Future<void> _init() async {
    try {
      await controller.initialize();
      await controller.setBackgroundColor(Colors.black);
      await controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
      await controller.addScriptToExecuteOnDocumentCreated(embedPageStartScript);
      controller.loadingState.listen(_onLoadingState);
      controller.onLoadError.listen((WebErrorStatus status) {
        // A cancelled load after the page is up is normal (a blocked pop-up).
        if (!_pageLoaded) {
          _fail();
        }
      });
      ready = true;
    } catch (error) {
      debugPrint('WebView2 not available: $error');
      initFailed = true;
    }
    notifyListeners();
  }

  /// Loads [url] in the background, so a view that opens it later finds it ready.
  Future<void> preload(String url) async {
    await ensureInit();
    if (ready && !_attached && _url != url) {
      _open(url);
    }
  }

  /// A view wants to show [url]: load it unless it is already loaded or loading.
  Future<void> attach(String url, {required VoidCallback onFailed, required VoidCallback onLoaded}) async {
    _onFailed = onFailed;
    _onLoaded = onLoaded;
    _attached = true;
    await ensureInit();
    if (!ready) {
      scheduleMicrotask(() => _onFailed?.call());
      return;
    }
    if (_url != url) {
      _open(url);
    } else if (_failed) {
      scheduleMicrotask(() => _onFailed?.call());
    } else if (_checkedOk) {
      scheduleMicrotask(() => _onLoaded?.call());
    } else if (_pageLoaded) {
      unawaited(controller.executeScript(embedAutoplayScript).catchError((Object error) {}));
    }
  }

  /// Loads the page again.
  void reload() {
    final String? url = _url;
    if (url != null && ready) {
      _open(url);
    }
  }

  /// The view left: forget the callbacks and stop the page (and its sound).
  void detach() {
    AppLog.info('embed view leaving: $_url', 'embed');
    _attached = false;
    _onFailed = null;
    _onLoaded = null;
    _watchdog?.cancel();
    _checkTimer?.cancel();
    _url = null;
    _pageLoaded = false;
    _failed = false;
    _checkedOk = false;
    if (ready) {
      unawaited(controller.loadUrl('about:blank').catchError((Object error) {}));
    }
  }

  void _open(String url) {
    _watchdog?.cancel();
    _checkTimer?.cancel();
    _url = url;
    _pageLoaded = false;
    _failed = false;
    _checkedOk = false;
    _watchdog = Timer(_loadTimeout, _fail);
    unawaited(controller.loadUrl(url).catchError((Object error) {}));
  }

  void _onLoadingState(LoadingState state) {
    if (state != LoadingState.navigationCompleted || _url == null || _failed) {
      return;
    }
    _pageLoaded = true;
    _watchdog?.cancel();
    if (_attached) {
      unawaited(controller.executeScript(embedAutoplayScript).catchError((Object error) {}));
    }
    _checkTimer?.cancel();
    _checkTimer = Timer(_checkDelay, _checkPage);
  }

  Future<void> _checkPage() async {
    if (_url == null || _failed) {
      return;
    }
    bool bad = false;
    try {
      final Object? result = await controller.executeScript(embedCheckScript);
      bad = result.toString().contains('bad');
    } catch (_) {
      // The page could not be asked. It did load, so keep it.
    }
    if (_url == null || _failed) {
      return;
    }
    if (bad) {
      _fail();
    } else {
      _checkedOk = true;
      _onLoaded?.call();
    }
  }

  void _fail() {
    if (_failed || _url == null) {
      return;
    }
    _failed = true;
    _watchdog?.cancel();
    _checkTimer?.cancel();
    _onFailed?.call();
  }
}
