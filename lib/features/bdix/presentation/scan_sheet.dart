import 'dart:io' show InternetAddress, InternetAddressType, NetworkInterface;

import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/bdix/data/bdix_scanner.dart';
import 'package:anisere/features/bdix/data/cidr.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showScanSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) => const ScanSheet(),
  );
}

class ScanSheet extends ConsumerStatefulWidget {
  const ScanSheet({super.key});

  @override
  ConsumerState<ScanSheet> createState() => _ScanSheetState();
}

class _ScanSheetState extends ConsumerState<ScanSheet> {
  final TextEditingController _targets = TextEditingController();
  final TextEditingController _ports = TextEditingController(text: '80, 8080, 8096');
  final List<String> _found = <String>[];
  ScanCancelToken? _token;
  bool _running = false;
  int _done = 0;
  int _total = 0;
  String? _message;

  @override
  void dispose() {
    _token?.cancel();
    _targets.dispose();
    _ports.dispose();
    super.dispose();
  }

  Future<void> _fillOwnNetwork() async {
    String? range;
    try {
      final List<NetworkInterface> interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final NetworkInterface nic in interfaces) {
        for (final InternetAddress address in nic.addresses) {
          final List<String> parts = address.address.split('.');
          if (range == null && parts.length == 4) {
            range = '${parts[0]}.${parts[1]}.${parts[2]}.0/24';
          }
        }
      }
    } catch (_) {
      range = null;
    }
    if (!mounted) {
      return;
    }
    final String? chosen = range;
    setState(() {
      if (chosen == null) {
        _message = 'Could not find your network address.';
      } else {
        _targets.text = chosen;
        _message = null;
      }
    });
  }

  Future<void> _start() async {
    final ({List<String> hosts, List<String> invalid}) targets = parseScanTargets(_targets.text);
    final List<int> ports = parsePorts(_ports.text);
    if (targets.hosts.isEmpty) {
      setState(() => _message = 'Enter at least one valid address or range, e.g. 10.0.0.0/24.');
      return;
    }
    final ScanCancelToken token = ScanCancelToken();
    setState(() {
      _token = token;
      _running = true;
      _done = 0;
      _total = targets.hosts.length * ports.length;
      _found.clear();
      _message = targets.invalid.isEmpty ? null : 'Ignored: ${targets.invalid.join(', ')}';
    });

    final BdixServers notifier = ref.read(bdixServersProvider.notifier);
    final List<BdixServer> servers = await ref.read(bdixScannerProvider).scan(
      hosts: targets.hosts,
      ports: ports,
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
          setState(() => _found.add(server.baseUrl));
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
      _message = token.isCancelled
          ? 'Stopped. Found ${servers.length}, added $added new.'
          : 'Done. Found ${servers.length}, added $added new.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Text(
            'Scan for BDIX servers',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Sends a short web request to every address on the ports below and adds servers that '
            'show a file listing. Up to 2048 addresses. Only scan networks you may use.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _targets,
            enabled: !_running,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Addresses or ranges',
              hintText: '10.0.0.0/24, 172.16.5.10',
              border: OutlineInputBorder(),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _running ? null : _fillOwnNetwork,
              icon: const Icon(Icons.wifi),
              label: const Text('Use my network (/24)'),
            ),
          ),
          TextField(
            controller: _ports,
            enabled: !_running,
            decoration: const InputDecoration(
              labelText: 'Ports',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          if (_running) ...<Widget>[
            LinearProgressIndicator(value: _total == 0 ? null : _done / _total),
            const SizedBox(height: 4),
            Text('Scanned $_done of $_total, found ${_found.length}'),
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
              label: const Text('Start scan'),
            ),
          if (_message != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(_message!),
          ],
          for (final String url in _found)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.check_circle_outline, color: Colors.greenAccent),
              title: Text(url),
            ),
        ],
      ),
    );
  }
}
