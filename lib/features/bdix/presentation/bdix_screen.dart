import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/core/widgets/error_view.dart';
import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/bdix/domain/bdix_probe_result.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:anisere/features/bdix/presentation/add_server_dialog.dart';
import 'package:anisere/features/bdix/presentation/catalog_scan_sheet.dart';
import 'package:anisere/features/bdix/presentation/import_dialog.dart';
import 'package:anisere/features/bdix/presentation/inspect_dialog.dart';
import 'package:anisere/features/bdix/presentation/scan_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class BdixScreen extends ConsumerWidget {
  const BdixScreen({super.key});

  void _onAction(BuildContext context, String action) {
    switch (action) {
      case 'add':
        showAddServerDialog(context);
      case 'catalog':
        showCatalogScanSheet(context);
      case 'scan':
        showScanSheet(context);
      case 'import':
        showImportDialog(context);
      case 'inspect':
        showInspectDialog(context);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<BdixServer>> serversAsync = ref.watch(bdixServersProvider);
    final BdixHealth health = ref.watch(bdixHealthProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('BDIX servers'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Check servers',
            icon: health.checking
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            onPressed: health.checking
                ? null
                : () => ref.read(bdixHealthProvider.notifier).refresh(),
          ),
          PopupMenuButton<String>(
            onSelected: (String action) => _onAction(context, action),
            itemBuilder: (BuildContext menuContext) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(value: 'catalog', child: Text('Find servers (known list)')),
              PopupMenuItem<String>(value: 'add', child: Text('Add server')),
              PopupMenuItem<String>(value: 'scan', child: Text('Scan address range')),
              PopupMenuItem<String>(value: 'import', child: Text('Import list')),
              PopupMenuItem<String>(value: 'inspect', child: Text('Check a server')),
            ],
          ),
        ],
      ),
      body: serversAsync.when(
        data: (List<BdixServer> servers) {
          if (servers.isEmpty) {
            return _EmptyState(onAction: (String action) => _onAction(context, action));
          }
          return _ServerList(servers: servers, health: health);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace stackTrace) => ErrorView(
          message: describeError(error),
          onRetry: () => ref.invalidate(bdixServersProvider),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAction});

  final void Function(String action) onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.dns_outlined, size: 48, color: AppColors.textSecondary),
            const SizedBox(height: 12),
            const Text(
              'No BDIX servers yet.',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'Find servers from the built-in list, add one, scan a range, or import a list. Without a reachable BDIX server '
              'the app plays from online sources.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: <Widget>[
                FilledButton(
                  onPressed: () => onAction('catalog'),
                  child: const Text('Find servers (known list)'),
                ),
                OutlinedButton(onPressed: () => onAction('add'), child: const Text('Add server')),
                OutlinedButton(onPressed: () => onAction('scan'), child: const Text('Scan address range')),
                OutlinedButton(onPressed: () => onAction('import'), child: const Text('Import list')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerList extends StatelessWidget {
  const _ServerList({required this.servers, required this.health});

  final List<BdixServer> servers;
  final BdixHealth health;

  String get _summary {
    if (health.checking) {
      return 'Checking servers...';
    }
    if (health.lastChecked == null) {
      return 'Not checked yet.';
    }
    final int enabled = servers.where((BdixServer s) => s.enabled).length;
    final int? fastest = health.fastestMs;
    final String speed = fastest == null ? '' : ', fastest $fastest ms';
    return '${health.reachableCount} of $enabled enabled servers reachable$speed';
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(_summary, style: const TextStyle(color: AppColors.textSecondary)),
        ),
        for (final BdixServer server in servers)
          _ServerTile(server: server, result: health.results[server.id]),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _ServerTile extends ConsumerWidget {
  const _ServerTile({required this.server, required this.result});

  final BdixServer server;
  final BdixProbeResult? result;

  ({String text, Color color}) _status() {
    if (!server.enabled) {
      return (text: 'Disabled', color: Colors.grey);
    }
    final BdixProbeResult? probe = result;
    if (probe == null) {
      return (text: 'Not checked', color: Colors.grey);
    }
    if (probe.reachable) {
      final int ms = probe.latencyMs ?? 0;
      final Color color = ms < 30
          ? Colors.greenAccent
          : ms < 100
              ? Colors.amber
              : Colors.orange;
      return (text: '$ms ms', color: color);
    }
    return (text: probe.error ?? 'Unreachable', color: Colors.redAccent);
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Delete server?'),
        content: Text(server.name),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await ref.read(bdixServersProvider.notifier).remove(server.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ({String text, Color color}) status = _status();
    return ListTile(
      leading: Icon(Icons.circle, size: 14, color: status.color),
      title: Text(server.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${server.kind == BdixKind.mediaServer ? 'Jellyfin/Emby  •  ' : ''}${server.baseUrl}  •  ${status.text}${result != null && result!.reachable ? '  •  Score: ${result!.score}/100' : ''}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Switch(
            value: server.enabled,
            onChanged: (bool value) {
              ref.read(bdixServersProvider.notifier).setEnabled(server.id, value);
            },
          ),
          PopupMenuButton<String>(
            onSelected: (String action) {
              if (action == 'delete') {
                _confirmDelete(context, ref);
              } else if (action == 'inspect') {
                showDialog<void>(
                  context: context,
                  builder: (BuildContext ctx) => InspectDialog(initialUrl: server.baseUrl),
                );
              }
            },
            itemBuilder: (BuildContext menuContext) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(value: 'inspect', child: Text('Inspect server')),
              PopupMenuItem<String>(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }
}
