import 'dart:io';

import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/core/utils/format_bytes.dart';
import 'package:anisere/core/utils/format_duration.dart';
import 'package:anisere/core/widgets/app_badge.dart';
import 'package:anisere/core/widgets/empty_state.dart';
import 'package:anisere/features/downloads/application/download_providers.dart';
import 'package:anisere/features/downloads/data/download_manager.dart';
import 'package:anisere/features/downloads/data/download_storage.dart';
import 'package:anisere/features/downloads/domain/download_task.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/media/presentation/widgets/network_poster.dart';
import 'package:anisere/features/player/domain/playback_source.dart';
import 'package:anisere/features/player/presentation/player_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens a completed [DownloadTask] in the universal MediaKit [PlayerScreen].
void playDownloadedTask(BuildContext context, DownloadTask task) {
  final File file = File(task.savePath);
  if (!file.existsSync()) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Offline file is missing from disk.')),
    );
    return;
  }

  final List<ExternalSubtitle> subs = <ExternalSubtitle>[
    for (final DownloadedSubtitle sub in task.subtitles)
      if (sub.localPath != null && File(sub.localPath!).existsSync())
        ExternalSubtitle(
          url: sub.localPath!,
          label: '${sub.label} (Offline)',
          language: sub.language,
        )
      else if (sub.url.isNotEmpty)
        ExternalSubtitle(
          url: sub.url,
          label: sub.label,
          language: sub.language,
        ),
  ];

  MediaModel? media;
  if (task.mediaId != null && task.mediaId!.contains(':')) {
    final List<String> parts = task.mediaId!.split(':');
    if (parts.length == 3) {
      final MetadataSource? src = MetadataSource.values
          .where((MetadataSource s) => s.name == parts[0])
          .firstOrNull;
      final MediaType? type = MediaType.values
          .where((MediaType t) => t.name == parts[1])
          .firstOrNull;
      final int? id = int.tryParse(parts[2]);
      if (src != null && type != null && id != null) {
        media = MediaModel(
          source: src,
          type: type,
          sourceId: id,
          title: task.title,
          posterUrl: task.posterUrl,
          seasonNumber: task.seasonNumber,
          episodeNumber: task.episodeNumber,
        );
      }
    }
  }

  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlayerScreen(
        source: PlaybackSource(
          url: task.savePath,
          title: task.title,
          subtitles: subs,
          mediaId: task.mediaId ?? task.id,
          seasonNumber: task.seasonNumber,
          episodeNumber: task.episodeNumber,
          isLocalFile: true,
          media: media,
        ),
      ),
    ),
  );
}

class DownloadsScreen extends ConsumerStatefulWidget {
  const DownloadsScreen({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  ConsumerState<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends ConsumerState<DownloadsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _showStorageDialog(BuildContext context) async {
    final DownloadManager manager = ref.read(downloadManagerProvider);
    final DownloadStorageStats stats = await manager.getStorageStats();
    final String? customDir = await manager.storage.getCustomDirectoryPath();
    if (!context.mounted) return;

    final TextEditingController dirController = TextEditingController(
      text: customDir ?? stats.directoryPath,
    );
    int concurrency = manager.maxConcurrentDownloads;

    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, void Function(void Function()) setLocalState) {
            return AlertDialog(
              title: const Text('Download Storage & Queue'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Used: ${formatBytes(stats.totalBytes)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Completed (${stats.completedFiles}): ${formatBytes(stats.completedBytes)}\n'
                      'Partial cache (${stats.partialFiles}): ${formatBytes(stats.partialBytes)}\n'
                      'Subtitles: ${formatBytes(stats.subtitleBytes)}',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: dirController,
                      decoration: const InputDecoration(
                        labelText: 'Download folder',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        TextButton(
                          onPressed: () async {
                            final String def =
                                await manager.storage.resolveDefaultDirectoryPath();
                            dirController.text = def;
                          },
                          child: const Text('Use default'),
                        ),
                        const Spacer(),
                        FilledButton.tonal(
                          onPressed: () async {
                            final bool ok =
                                await manager.setDownloadDirectory(dirController.text);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok
                                        ? 'Download folder updated.'
                                        : 'Folder is not writable.',
                                  ),
                                ),
                              );
                            }
                            ref.invalidate(downloadStorageStatsProvider);
                          },
                          child: const Text('Apply'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        const Expanded(child: Text('Max concurrent downloads')),
                        DropdownButton<int>(
                          value: concurrency,
                          items: <int>[1, 2, 3, 4]
                              .map(
                                (int n) => DropdownMenuItem<int>(
                                  value: n,
                                  child: Text('$n'),
                                ),
                              )
                              .toList(),
                          onChanged: (int? v) async {
                            if (v == null) return;
                            setLocalState(() => concurrency = v);
                            await manager.setMaxConcurrentDownloads(v);
                          },
                        ),
                      ],
                    ),
                    const Divider(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.cleaning_services_outlined),
                      title: const Text('Clean orphaned .part cache'),
                      onTap: () async {
                        final int freed = await manager.cleanOrphanedPartFiles();
                        ref.invalidate(downloadStorageStatsProvider);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Freed ${formatBytes(freed)}.')),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    );
    dirController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<DownloadTask> allTasks = ref.watch(downloadTasksProvider);
    final List<DownloadTask> queueTasks = allTasks
        .where(
          (DownloadTask t) =>
              t.isDownloading || t.isPending || t.isPaused,
        )
        .toList();
    final List<DownloadTask> completedTasks =
        allTasks.where((DownloadTask t) => t.isCompleted).toList();
    final List<DownloadTask> historyTasks = allTasks
        .where((DownloadTask t) => t.isFailed || t.isCancelled || t.isCompleted)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Downloads', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: <Widget>[
          IconButton(
            tooltip: 'Storage & Queue settings',
            icon: const Icon(Icons.folder_outlined),
            onPressed: () => _showStorageDialog(context),
          ),
          PopupMenuButton<String>(
            onSelected: (String action) async {
              final DownloadManager manager = ref.read(downloadManagerProvider);
              switch (action) {
                case 'retry_failed':
                  await manager.retryAllFailed();
                case 'clear_history':
                  await manager.clearHistory();
                case 'clean_cache':
                  final int freed = await manager.cleanOrphanedPartFiles();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Freed ${formatBytes(freed)}.')),
                    );
                  }
              }
            },
            itemBuilder: (_) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(value: 'retry_failed', child: Text('Retry all failed')),
              PopupMenuItem<String>(value: 'clean_cache', child: Text('Clean partial cache')),
              PopupMenuItem<String>(
                value: 'clear_history',
                child: Text('Clear failed & cancelled'),
              ),
            ],
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.accent,
          tabs: <Widget>[
            Tab(text: 'Queue (${queueTasks.length})'),
            Tab(text: 'Offline (${completedTasks.length})'),
            Tab(text: 'History (${historyTasks.length})'),
          ],
        ),
      ),
      body: Column(
        children: <Widget>[
          const _StorageBanner(),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: <Widget>[
                _TaskListView(
                  tasks: queueTasks,
                  emptyIcon: Icons.downloading_outlined,
                  emptyTitle: 'No active or queued downloads',
                  emptyMessage:
                      'Start a download from any movie, series, anime, BDIX match, or torrent.',
                ),
                _TaskListView(
                  tasks: completedTasks,
                  emptyIcon: Icons.offline_pin_outlined,
                  emptyTitle: 'Offline library is empty',
                  emptyMessage:
                      'Completed downloads appear here and can be played without an internet connection.',
                  offlineGridStyle: false,
                ),
                _TaskListView(
                  tasks: historyTasks,
                  emptyIcon: Icons.history,
                  emptyTitle: 'No download history yet',
                  emptyMessage: 'Completed, failed, and cancelled downloads will be listed here.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StorageBanner extends ConsumerWidget {
  const _StorageBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<DownloadStorageStats> statsAsync = ref.watch(downloadStorageStatsProvider);
    return statsAsync.maybeWhen(
      data: (DownloadStorageStats stats) {
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: AppColors.surface,
          child: Row(
            children: <Widget>[
              const Icon(Icons.storage, size: 16, color: AppColors.textSecondary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${formatBytes(stats.totalBytes)} used • ${stats.completedFiles} offline file(s)',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (stats.partialBytes > 0)
                Text(
                  'Cache: ${formatBytes(stats.partialBytes)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
            ],
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}

class _TaskListView extends StatelessWidget {
  const _TaskListView({
    required this.tasks,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptyMessage,
    this.offlineGridStyle = false,
  });

  final List<DownloadTask> tasks;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptyMessage;
  final bool offlineGridStyle;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return AppEmptyState(
        icon: emptyIcon,
        title: emptyTitle,
        message: emptyMessage,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: tasks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (BuildContext context, int index) {
        return _DownloadTaskCard(task: tasks[index]);
      },
    );
  }
}

class _DownloadTaskCard extends ConsumerWidget {
  const _DownloadTaskCard({required this.task});

  final DownloadTask task;

  String _statusLine() {
    switch (task.status) {
      case DownloadStatus.pending:
        return 'Queued • ${task.priority.label} priority';
      case DownloadStatus.downloading:
        final String pct = task.totalBytes > 0
            ? '${(task.progress * 100).toStringAsFixed(1)}%'
            : formatBytes(task.downloadedBytes);
        final String total = task.totalBytes > 0 ? ' of ${formatBytes(task.totalBytes)}' : '';
        final String speed = task.speedBytesPerSec > 0 ? ' • ${formatSpeed(task.speedBytesPerSec)}' : '';
        final int? eta = task.estimatedSecondsRemaining;
        final String etaStr = eta != null ? ' • ETA ${formatDuration(Duration(seconds: eta))}' : '';
        return '$pct$total$speed$etaStr';
      case DownloadStatus.paused:
        final String rangeNote = task.resumable ? 'Resumable' : 'Restart on resume';
        return 'Paused • ${formatBytes(task.downloadedBytes)}'
            '${task.totalBytes > 0 ? ' / ${formatBytes(task.totalBytes)}' : ''} • $rangeNote';
      case DownloadStatus.completed:
        return 'Offline ready • ${formatBytes(task.totalBytes)}'
            '${task.integrityVerified ? ' • Verified' : ''}';
      case DownloadStatus.failed:
        return task.error ?? 'Download failed';
      case DownloadStatus.cancelled:
        return 'Cancelled';
    }
  }

  void _showTaskDetails(BuildContext context, DownloadManager manager) {
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        content: SingleChildScrollView(
          child: SelectableText(
            'Status: ${task.status.name}\n'
            'Source: ${task.sourceType.name.toUpperCase()}\n'
            'Priority: ${task.priority.label}\n'
            'Quality: ${task.quality ?? 'Default'}\n'
            'Format: ${task.format ?? 'Auto'}\n'
            'Size: ${formatBytes(task.downloadedBytes)} / ${formatBytes(task.totalBytes)}\n'
            'Range resume: ${task.resumable ? 'Supported' : 'Not supported / unverified'}\n'
            'Integrity verified: ${task.integrityVerified ? 'Yes' : 'No'}\n'
            'Subtitles: ${task.subtitles.length}\n'
            'File: ${task.savePath}\n'
            'URL: ${task.url}'
            '${task.error != null ? '\nError: ${task.error}' : ''}',
            style: const TextStyle(fontSize: 12),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DownloadManager manager = ref.read(downloadManagerProvider);

    return Card(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: task.isCompleted
            ? () => playDownloadedTask(context, task)
            : () => _showTaskDetails(context, manager),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 56,
                  height: 78,
                  child: task.posterUrl != null
                      ? NetworkPoster(url: task.posterUrl)
                      : Container(
                          color: Colors.white10,
                          child: Icon(
                            task.isCompleted ? Icons.movie_outlined : Icons.downloading,
                            color: AppColors.textSecondary,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: <Widget>[
                        if (task.quality != null && task.quality!.isNotEmpty)
                          AppBadge(label: task.quality!),
                        AppBadge(label: task.sourceType.name.toUpperCase()),
                        if (task.subtitles.isNotEmpty)
                          AppBadge(label: '${task.subtitles.length} SUB'),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (task.isDownloading || task.isPending || task.isPaused)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: task.totalBytes > 0 ? task.progress : null,
                            minHeight: 5,
                            backgroundColor: Colors.white12,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              task.isPaused ? Colors.amber : AppColors.accent,
                            ),
                          ),
                        ),
                      ),
                    Text(
                      _statusLine(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: task.isFailed ? Colors.redAccent : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (task.isCompleted)
                    IconButton(
                      tooltip: 'Play offline',
                      icon: const Icon(Icons.play_circle_fill, color: AppColors.accent, size: 30),
                      onPressed: () => playDownloadedTask(context, task),
                    )
                  else if (task.isDownloading || task.isPending)
                    IconButton(
                      tooltip: 'Pause',
                      icon: const Icon(Icons.pause_circle_outline),
                      onPressed: () => manager.pause(task.id),
                    )
                  else if (task.isPaused || task.isFailed || task.isCancelled)
                    IconButton(
                      tooltip: task.isFailed ? 'Retry' : 'Resume',
                      icon: Icon(task.isFailed ? Icons.refresh : Icons.play_arrow),
                      onPressed: () => manager.resume(task.id),
                    ),
                  PopupMenuButton<String>(
                    onSelected: (String action) async {
                      switch (action) {
                        case 'details':
                          _showTaskDetails(context, manager);
                        case 'front':
                          await manager.moveToFront(task.id);
                        case 'prio_high':
                          await manager.setPriority(task.id, DownloadPriority.high);
                        case 'prio_normal':
                          await manager.setPriority(task.id, DownloadPriority.normal);
                        case 'prio_low':
                          await manager.setPriority(task.id, DownloadPriority.low);
                        case 'cancel':
                          await manager.cancel(task.id);
                        case 'remove':
                          await manager.remove(task.id, deleteFile: true);
                      }
                    },
                    itemBuilder: (_) => <PopupMenuEntry<String>>[
                      const PopupMenuItem<String>(value: 'details', child: Text('Details')),
                      if (task.isPending)
                        const PopupMenuItem<String>(value: 'front', child: Text('Move to top')),
                      if (task.isPending || task.isPaused) ...<PopupMenuEntry<String>>[
                        const PopupMenuItem<String>(
                          value: 'prio_high',
                          child: Text('Priority: High'),
                        ),
                        const PopupMenuItem<String>(
                          value: 'prio_normal',
                          child: Text('Priority: Normal'),
                        ),
                        const PopupMenuItem<String>(
                          value: 'prio_low',
                          child: Text('Priority: Low'),
                        ),
                      ],
                      if (task.isActive || task.isPaused)
                        const PopupMenuItem<String>(value: 'cancel', child: Text('Cancel')),
                      const PopupMenuItem<String>(
                        value: 'remove',
                        child: Text('Remove & delete file'),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
