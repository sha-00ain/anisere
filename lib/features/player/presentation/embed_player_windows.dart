import 'package:anisere/features/player/application/windows_web_host.dart';
import 'package:flutter/material.dart';
import 'package:webview_windows/webview_windows.dart';

/// The embedded provider page on Windows, in the shared WebView2 view (see [WindowsWebHost]).
/// Same behaviour as the Android/iOS view: the page loads straight away, pop-ups are denied, the
/// video starts by itself, and a page that fails to load or stays empty is reported so the next
/// source can take over.
///
/// Needs the Microsoft Edge WebView2 Runtime (installed with Windows 11 and recent Windows 10).
/// When it is missing, the source is reported as failed.
class WindowsEmbedView extends StatefulWidget {
  const WindowsEmbedView({
    super.key,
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
  State<WindowsEmbedView> createState() => _WindowsEmbedViewState();
}

class _WindowsEmbedViewState extends State<WindowsEmbedView> {
  final WindowsWebHost _host = WindowsWebHost.instance;

  @override
  void initState() {
    super.initState();
    _attach();
  }

  void _attach() {
    _host.attach(
      widget.url,
      onFailed: () => widget.onPlaybackError?.call(),
      onLoaded: () => widget.onLoaded?.call(),
    );
  }

  @override
  void didUpdateWidget(WindowsEmbedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _attach();
    } else if (oldWidget.reloadToken != widget.reloadToken) {
      _host.reload();
    }
  }

  @override
  void dispose() {
    _host.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: ListenableBuilder(
        listenable: _host,
        builder: (BuildContext context, Widget? child) =>
            _host.ready ? Webview(_host.controller) : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}
