import 'package:anisere/core/utils/task_pool.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('limits concurrency and keeps the input order', () async {
    int running = 0;
    int peak = 0;

    final List<int> results = await runPooled<int, int>(<int>[1, 2, 3, 4, 5, 6], 2, (int n) async {
      running++;
      if (running > peak) {
        peak = running;
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
      running--;
      return n * 10;
    });

    expect(results, <int>[10, 20, 30, 40, 50, 60]);
    expect(peak, 2);
  });

  test('handles empty input', () async {
    final List<int> results = await runPooled<int, int>(<int>[], 4, (int n) async => n);

    expect(results, isEmpty);
  });

  test('stops starting new items once cancelled', () async {
    bool cancelled = false;

    final List<int> results = await runPooled<int, int>(
      <int>[1, 2, 3, 4],
      1,
      (int n) async {
        if (n == 2) {
          cancelled = true;
        }
        return n;
      },
      isCancelled: () => cancelled,
    );

    expect(results, <int>[1, 2]);
  });

  test('reports progress', () async {
    final List<int> progress = <int>[];

    await runPooled<int, int>(
      <int>[1, 2, 3],
      1,
      (int n) async => n,
      onProgress: (int done, int total) => progress.add(done),
    );

    expect(progress, <int>[1, 2, 3]);
  });
}
