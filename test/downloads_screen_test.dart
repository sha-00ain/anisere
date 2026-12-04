import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/downloads/application/download_providers.dart';
import 'package:anisere/features/downloads/domain/download_task.dart';
import 'package:anisere/features/downloads/presentation/downloads_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeDownloadTasksNotifier extends DownloadTasksNotifier {
  _FakeDownloadTasksNotifier(this._initial);
  final List<DownloadTask> _initial;

  @override
  List<DownloadTask> build() => _initial;
}

void main() {
  testWidgets('DownloadsScreen renders Queue, Offline, and History tabs with tasks',
      (WidgetTester tester) async {
    final List<DownloadTask> sampleTasks = <DownloadTask>[
      DownloadTask(
        id: 'q1',
        url: 'https://example.com/ep1.mp4',
        title: 'Episode 1',
        fileName: 'ep1.mp4',
        savePath: '/tmp/ep1.mp4',
        totalBytes: 1000,
        downloadedBytes: 500,
        speedBytesPerSec: 100,
        status: DownloadStatus.downloading,
        quality: '1080p',
        createdAt: DateTime.now(),
      ),
      DownloadTask(
        id: 'c1',
        url: 'https://example.com/ep0.mp4',
        title: 'Episode 0',
        fileName: 'ep0.mp4',
        savePath: '/tmp/ep0.mp4',
        totalBytes: 2000,
        downloadedBytes: 2000,
        status: DownloadStatus.completed,
        integrityVerified: true,
        createdAt: DateTime.now(),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          downloadTasksProvider.overrideWith(() => _FakeDownloadTasksNotifier(sampleTasks)),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const DownloadsScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Queue (1)'), findsOneWidget);
    expect(find.text('Offline (1)'), findsOneWidget);
    expect(find.text('History (1)'), findsOneWidget);
    expect(find.text('Episode 1'), findsOneWidget);

    await tester.tap(find.text('Offline (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Episode 0'), findsOneWidget);
  });
}
