import 'package:anisere/features/downloads/data/download_manager.dart';
import 'package:anisere/features/downloads/data/download_storage.dart';
import 'package:anisere/features/downloads/domain/download_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final Provider<DownloadManager> downloadManagerProvider = Provider<DownloadManager>((Ref ref) {
  final DownloadManager manager = DownloadManager();
  manager.init();
  ref.onDispose(manager.dispose);
  return manager;
});

class DownloadTasksNotifier extends Notifier<List<DownloadTask>> {
  @override
  List<DownloadTask> build() {
    final DownloadManager manager = ref.watch(downloadManagerProvider);
    void onUpdate() {
      state = manager.tasks;
    }

    manager.addListener(onUpdate);
    ref.onDispose(() => manager.removeListener(onUpdate));
    return manager.tasks;
  }
}

final NotifierProvider<DownloadTasksNotifier, List<DownloadTask>> downloadTasksProvider =
    NotifierProvider<DownloadTasksNotifier, List<DownloadTask>>(DownloadTasksNotifier.new);

final Provider<List<DownloadTask>> activeDownloadsProvider = Provider<List<DownloadTask>>((Ref ref) {
  final List<DownloadTask> tasks = ref.watch(downloadTasksProvider);
  return tasks
      .where(
        (DownloadTask t) =>
            t.status == DownloadStatus.downloading || t.status == DownloadStatus.pending,
      )
      .toList();
});

final Provider<List<DownloadTask>> pendingDownloadsProvider = Provider<List<DownloadTask>>((Ref ref) {
  final List<DownloadTask> tasks = ref.watch(downloadTasksProvider);
  return tasks.where((DownloadTask t) => t.status == DownloadStatus.pending).toList();
});

final Provider<List<DownloadTask>> pausedDownloadsProvider = Provider<List<DownloadTask>>((Ref ref) {
  final List<DownloadTask> tasks = ref.watch(downloadTasksProvider);
  return tasks.where((DownloadTask t) => t.status == DownloadStatus.paused).toList();
});

final Provider<List<DownloadTask>> completedDownloadsProvider =
    Provider<List<DownloadTask>>((Ref ref) {
  final List<DownloadTask> tasks = ref.watch(downloadTasksProvider);
  return tasks.where((DownloadTask t) => t.status == DownloadStatus.completed).toList();
});

final Provider<List<DownloadTask>> failedDownloadsProvider = Provider<List<DownloadTask>>((Ref ref) {
  final List<DownloadTask> tasks = ref.watch(downloadTasksProvider);
  return tasks.where((DownloadTask t) => t.status == DownloadStatus.failed).toList();
});

final FutureProvider<DownloadStorageStats> downloadStorageStatsProvider =
    FutureProvider<DownloadStorageStats>((Ref ref) async {
  ref.watch(downloadTasksProvider);
  return ref.read(downloadManagerProvider).getStorageStats();
});
