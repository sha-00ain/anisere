import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/core/utils/format_bytes.dart';
import 'package:anisere/features/downloads/presentation/downloads_screen.dart';
import 'package:anisere/features/torrent/application/torrent_providers.dart';
import 'package:anisere/features/torrent/data/torrent_engine.dart';
import 'package:anisere/features/torrent/domain/torrent_models.dart';
import 'package:anisere/features/torrent/presentation/add_torrent_sheet.dart';
import 'package:anisere/features/torrent/presentation/torrent_play_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class TorrentsScreen extends ConsumerWidget {
  const TorrentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<TorrentStatus> torrents = ref.watch(torrentsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Torrents'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Download Manager',
            icon: const Icon(Icons.download_done_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const DownloadsScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAddTorrentSheet(context),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: torrents.isEmpty
          ? const _EmptyState()
          : ListView.separated(
              padding: const EdgeInsets.only(bottom: 88),
              itemCount: torrents.length,
              separatorBuilder: (BuildContext context, int index) => const Divider(height: 1),
              itemBuilder: (BuildContext context, int index) =>
                  _TorrentTile(torrent: torrents[index]),
            ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.downloading, size: 48, color: AppColors.textSecondary),
            SizedBox(height: 12),
            Text(
              'No torrents yet.',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 4),
            Text(
              'Add a magnet link, a .torrent URL, or a local .torrent file for content you have '
              'the right to use. You can start watching while it downloads.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _TorrentTile extends ConsumerWidget {
  const _TorrentTile({required this.torrent});

  final TorrentStatus torrent;

  String get _subtitle {
    final String? error = torrent.error;
    if (error != null) {
      return error;
    }
    if (!torrent.hasMetadata) {
      return '${torrent.stateLabel} • ${torrent.peers} peers';
    }
    final String percent = '${(torrent.progress * 100).toStringAsFixed(1)}%';
    final String state = torrent.isPaused ? 'Paused' : torrent.stateLabel;
    return '$state • $percent • ${formatBytes(torrent.totalDone)} of '
        '${formatBytes(torrent.totalWanted)} • ${formatSpeed(torrent.downloadRate)} • '
        '${torrent.peers} peers (${torrent.seeds} seeds)';
  }

  void _play(BuildContext context) {
    showTorrentPlayDialog(context, torrentId: torrent.id, title: torrent.name);
  }

  void _showDetails(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TorrentDetailsSheet(torrent: torrent),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TorrentsNotifier notifier = ref.read(torrentsProvider.notifier);
    return ListTile(
      title: Text(torrent.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SizedBox(height: 4),
          LinearProgressIndicator(value: torrent.hasMetadata ? torrent.progress : null),
          const SizedBox(height: 4),
          Text(_subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ),
      onTap: () => _play(context),
      trailing: PopupMenuButton<String>(
        onSelected: (String action) {
          switch (action) {
            case 'play':
              _play(context);
            case 'files':
              _showDetails(context);
            case 'toggle':
              if (torrent.isPaused) {
                notifier.resume(torrent.id);
              } else {
                notifier.pause(torrent.id);
              }
            case 'remove':
              notifier.remove(torrent.id);
          }
        },
        itemBuilder: (BuildContext menuContext) => <PopupMenuEntry<String>>[
          const PopupMenuItem<String>(value: 'play', child: Text('Stream / Play')),
          const PopupMenuItem<String>(value: 'files', child: Text('Files & details')),
          PopupMenuItem<String>(
            value: 'toggle',
            child: Text(torrent.isPaused ? 'Resume' : 'Pause'),
          ),
          const PopupMenuItem<String>(value: 'remove', child: Text('Remove and delete files')),
        ],
      ),
    );
  }
}

class _TorrentDetailsSheet extends ConsumerStatefulWidget {
  const _TorrentDetailsSheet({required this.torrent});

  final TorrentStatus torrent;

  @override
  ConsumerState<_TorrentDetailsSheet> createState() => _TorrentDetailsSheetState();
}

class _TorrentDetailsSheetState extends ConsumerState<_TorrentDetailsSheet> {
  @override
  Widget build(BuildContext context) {
    final List<TorrentStatus> all = ref.watch(torrentsProvider);
    final TorrentStatus current = all.firstWhere(
      (TorrentStatus t) => t.id == widget.torrent.id,
      orElse: () => widget.torrent,
    );
    final TorrentEngine engine = ref.read(torrentEngineProvider);
    final List<TorrentFileEntry> files = engine.files(current.id);

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (BuildContext context, ScrollController scrollController) {
        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Text(
              current.name,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'Status: ${current.stateLabel} • ${(current.progress * 100).toStringAsFixed(1)}%\n'
              'Down: ${formatSpeed(current.downloadRate)} • Up: ${formatSpeed(current.uploadRate)}\n'
              'Peers: ${current.peers} • Seeds: ${current.seeds}'
              '${current.infoHash != null ? '\nHash: ${current.infoHash}' : ''}'
              '${current.savePath != null ? '\nFolder: ${current.savePath}' : ''}',
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 14),
            const Text('Files', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 6),
            if (files.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Waiting for torrent metadata to list files...',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              )
            else
              for (final TorrentFileEntry file in files)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    file.isStreamable
                        ? Icons.movie_outlined
                        : (file.isSubtitle ? Icons.subtitles_outlined : Icons.insert_drive_file_outlined),
                  ),
                  title: Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${formatBytes(file.downloadedBytes)} / ${formatBytes(file.size)} • '
                    'Priority: ${file.priority.label}',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (file.isStreamable)
                        IconButton(
                          tooltip: 'Play file',
                          icon: const Icon(Icons.play_arrow),
                          onPressed: () {
                            Navigator.of(context).pop();
                            showTorrentPlayDialog(
                              context,
                              torrentId: current.id,
                              title: file.name.split('/').last,
                              fileIndex: file.index,
                            );
                          },
                        ),
                      PopupMenuButton<TorrentFilePriority>(
                        tooltip: 'File priority',
                        icon: const Icon(Icons.tune, size: 18),
                        onSelected: (TorrentFilePriority p) {
                          ref
                              .read(torrentsProvider.notifier)
                              .setFilePriority(current.id, file.index, p);
                          setState(() {});
                        },
                        itemBuilder: (_) => <PopupMenuEntry<TorrentFilePriority>>[
                          for (final TorrentFilePriority p in TorrentFilePriority.values)
                            PopupMenuItem<TorrentFilePriority>(
                              value: p,
                              child: Text('Priority: ${p.label}'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
          ],
        );
      },
    );
  }
}
