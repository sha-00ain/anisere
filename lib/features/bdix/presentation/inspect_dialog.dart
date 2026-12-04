import 'package:anisere/features/bdix/data/server_inspector.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showInspectDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => const InspectDialog(),
  );
}

/// "Check a server": opens an address and says what it is (file listing, Jellyfin/Emby, or a
/// custom website), so you can see why the app does or does not find media on it.
class InspectDialog extends ConsumerStatefulWidget {
  const InspectDialog({super.key, this.initialUrl});

  final String? initialUrl;

  @override
  ConsumerState<InspectDialog> createState() => _InspectDialogState();
}

class _InspectDialogState extends ConsumerState<InspectDialog> {
  late final TextEditingController _url = TextEditingController(text: widget.initialUrl ?? '');
  bool _busy = false;
  String? _error;
  String? _report;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final String? normalized = normalizeBaseUrl(_url.text);
    if (normalized == null) {
      setState(() => _error = 'Enter a valid address, e.g. 10.0.0.5 or http://10.0.0.5:8096/');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _report = null;
    });
    final ServerReport report =
        await inspectServer(ref.read(httpClientProvider), Uri.parse(normalized));
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _report = report.text;
    });
  }

  @override
  Widget build(BuildContext context) {
    final String? report = _report;
    return AlertDialog(
      title: const Text('Check a server'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Address',
                hintText: 'http://10.0.0.5/',
                errorText: _error,
              ),
            ),
            if (_busy) ...<Widget>[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (report != null) ...<Widget>[
              const SizedBox(height: 12),
              SelectableText(report, style: const TextStyle(fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        if (report != null)
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: report)),
            child: const Text('Copy'),
          ),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
        FilledButton(onPressed: _busy ? null : _check, child: const Text('Check')),
      ],
    );
  }
}
