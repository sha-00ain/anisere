/// Runs [task] for every item with at most [concurrency] running at once.
/// Results keep the input order. Items not started because [isCancelled] turned true are skipped.
/// [task] must not throw.
Future<List<R>> runPooled<T, R>(
  List<T> items,
  int concurrency,
  Future<R> Function(T item) task, {
  bool Function()? isCancelled,
  void Function(int done, int total)? onProgress,
}) async {
  final Map<int, R> results = <int, R>{};
  int next = 0;
  int finished = 0;

  Future<void> worker() async {
    while (true) {
      if (isCancelled != null && isCancelled()) {
        return;
      }
      final int index = next;
      if (index >= items.length) {
        return;
      }
      next++;
      final R value = await task(items[index]);
      results[index] = value;
      finished++;
      onProgress?.call(finished, items.length);
    }
  }

  int workers = concurrency < 1 ? 1 : concurrency;
  if (workers > items.length) {
    workers = items.length;
  }
  await Future.wait(<Future<void>>[for (int i = 0; i < workers; i++) worker()]);

  final List<int> keys = results.keys.toList()..sort();
  return <R>[for (final int key in keys) results[key] as R];
}
