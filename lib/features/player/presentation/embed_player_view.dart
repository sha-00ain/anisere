import 'package:anisere/features/player/application/embed_page_host.dart';
import 'package:anisere/features/player/domain/embed_navigation.dart';
import 'package:anisere/features/player/presentation/embed_player_windows.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Shows a provider's own player page inside the app, the way the reference app does: the page
/// is loaded straight away (no search), pop-ups are blocked, the video starts by itself, and the
/// source is reported as failed when the page cannot load or stays empty, so the next source can
/// take over.
///
/// Full screen is handled here too. The page asks the WebView for a full-screen view; without a
/// handler that view is never shown and the screen stays blank or white.
class EmbedPlayerView extends StatelessWidget {
  const EmbedPlayerView({
    super.key,
    required this.url,
    this.onPlaybackError,
    this.onLoaded,
    this.reloadToken = 0,
  });

  final String url;

  /// The page could not load, timed out or stayed empty: try another source.
  final VoidCallback? onPlaybackError;

  /// The page loaded and looks like a player: this source works.
  final VoidCallback? onLoaded;

  /// Change this number to reload the page.
  final int reloadToken;

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform == TargetPlatform.windows) {
      return WindowsEmbedView(
        url: url,
        onPlaybackError: onPlaybackError,
        onLoaded: onLoaded,
        reloadToken: reloadToken,
      );
    }
    return _WebViewEmbedPlayer(
      url: url,
      onPlaybackError: onPlaybackError,
      onLoaded: onLoaded,
      reloadToken: reloadToken,
    );
  }
}

class _WebViewEmbedPlayer extends StatefulWidget {
  const _WebViewEmbedPlayer({
    required this.url,
    this.onPlaybackError,
    this.onLoaded,
    this.reloadToken = 0,
  });

  final String url;
  final VoidCallback? onPlaybackError;
  final VoidCallback? onLoaded;
  final int reloadToken;

  @override
  State<_WebViewEmbedPlayer> createState() => _WebViewEmbedPlayerState();
}

class _WebViewEmbedPlayerState extends State<_WebViewEmbedPlayer> {
  EmbedPageHost? _host;
  bool _fullscreenOpen = false;
  VoidCallback? _hideFullscreen;

  @override
  void initState() {
    super.initState();
    _useHost();
  }

  /// Takes the page that was loaded ahead of time for this address, or loads it now.
  void _useHost() {
    final EmbedPageHost host = EmbedPageCache.instance.take(widget.url) ?? EmbedPageHost(widget.url);
    _host = host;
    host.attach(
      onFailed: () => widget.onPlaybackError?.call(),
      onLoaded: () => widget.onLoaded?.call(),
      onShowFullscreen: _showFullscreen,
      onHideFullscreen: _closeFullscreenFromPage,
    );
  }

  @override
  void didUpdateWidget(_WebViewEmbedPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _host?.dispose();
      _useHost();
    } else if (oldWidget.reloadToken != widget.reloadToken) {
      _host?.reload();
    }
  }

  void _restoreSystemUi() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  }

  /// The page asked for full screen: show the video it gave us on a black full-screen route.
  void _showFullscreen(Widget view, VoidCallback onHidden) {
    if (!mounted || _fullscreenOpen) {
      return;
    }
    _fullscreenOpen = true;
    _hideFullscreen = onHidden;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    Navigator.of(context, rootNavigator: true)
        .push(
      MaterialPageRoute<void>(
        builder: (BuildContext routeContext) => Scaffold(
          backgroundColor: Colors.black,
          body: SizedBox.expand(child: view),
        ),
      ),
    )
        .then((_) {
      _restoreSystemUi();
      if (_fullscreenOpen) {
        // The user went back: tell the page its full-screen view is gone.
        _fullscreenOpen = false;
        _hideFullscreen?.call();
      }
    });
  }

  /// The page left full screen by itself (its own button): close the route.
  void _closeFullscreenFromPage() {
    if (!_fullscreenOpen) {
      return;
    }
    _fullscreenOpen = false;
    if (mounted) {
      Navigator.of(context, rootNavigator: true).maybePop();
    }
  }

  @override
  void dispose() {
    if (_fullscreenOpen) {
      _fullscreenOpen = false;
      _restoreSystemUi();
    }
    _host?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final EmbedPageHost? host = _host;
    if (!embedPlaybackSupported || host == null) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Embedded servers are not available on this platform. '
              'Use a BDIX or direct source.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ),
      );
    }
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          WebViewWidget(key: ObjectKey(host), controller: host.controller),
          ListenableBuilder(
            listenable: host,
            builder: (BuildContext context, Widget? child) => host.progress < 100
                ? const Align(
                    alignment: Alignment.topCenter,
                    child: LinearProgressIndicator(minHeight: 3),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
