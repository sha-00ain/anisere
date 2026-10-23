import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/bdix/data/bdix_catalog.dart';
import 'package:anisere/features/bdix/data/bdix_scanner.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showCatalogScanSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) => const CatalogScanSheet(),
  );
}

/// Checks every address of the built-in list and adds the ones that work on your connection.
class CatalogScanSheet extends ConsumerStatefulWidget {
  const CatalogScanSheet({super.key});

  @override
  ConsumerState<CatalogScanSheet> createState() => _CatalogScanSheetState();
}

class _CatalogScanSheetState extends ConsumerState<CatalogScanSheet> {
  final List<String> _found = <String>[];
  ScanCancelToken? _token;
  bool _running = false;
  int _done = 0;
  int _total = 0;
  String? _message;

  @override
  void dispose() {
    _token?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final BdixServers notifier = ref.read(bdixServersProvider.notifier);
    final BdixScanner scanner = ref.read(bdixScannerProvider);
    final Future<List<CatalogCandidate>> Function() loader = ref.read(bdixCatalogLoaderProvider);

    setState(() {
      _running = true;
      _done = 0;
      _total = 0;
      _found.clear();
      _message = null;
    });
    final List<CatalogCandidate> candidates = await loader();
    if (!mounted) {
      return;
    }
    if (candidates.isEmpty) {
      setState(() {
        _running = false;
        _message = 'The built-in server list is empty.';
      });
      return;
    }

    final ScanCancelToken token = ScanCancelToken();
    setState(() {
      _token = token;
      _total = candidates.length;
    });
    final List<BdixServer> servers = await scanner.scanCandidates(
      candidates: candidates,
      cancel: token,
      onProgress: (int done, int total, int found) {
        if (mounted) {
          setState(() {
            _done = done;
            _total = total;
          });
        }
      },
      onFound: (BdixServer server) {
        if (mounted) {
          setState(() => _found.add(server.name));
        }
      },
    );
    final int added = await notifier.addAll(servers);
    if (!mounted) {
      return;
    }
    if (added > 0) {
      ref.read(bdixHealthProvider.notifier).refresh();
    }
    setState(() {
      _running = false;
      final String prefix = token.isCancelled ? 'Stopped.' : 'Done.';
      _message = servers.isEmpty
          ? '$prefix No working server found. You must be on the ISP network (not mobile data).'
          : '$prefix Found ${servers.length}, added $added new.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Text(
            'Find servers on my network',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Checks every address of the built-in server list. Servers that answer and show a '
            'file listing are added. Works only on the network of the ISP that hosts them.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          if (_running) ...<Widget>[
            LinearProgressIndicator(value: _total == 0 ? null : _done / _total),
            const SizedBox(height: 4),
            Text('Checked $_done of $_total, found ${_found.length}'),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _token?.cancel(),
              icon: const Icon(Icons.stop),
              label: const Text('Stop'),
            ),
          ] else
            FilledButton.icon(
              onPressed: _start,
              icon: const Icon(Icons.radar),
              label: const Text('Start'),
            ),
          if (_message != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(_message!),
          ],
          for (final String name in _found)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.check_circle_outline, color: Colors.greenAccent),
              title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ],
      ),
    );
  }
}
