import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/player/presentation/track_sheet.dart';
import 'package:anisere/features/sources/application/source_session.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter/material.dart';

/// A row of source buttons ([BDIX] [Internet Archive] ...) with their state, plus a Files button
/// when the current source has several files or episodes.
class SourceBar extends StatelessWidget {
  const SourceBar({super.key, required this.session});

  final SourceSession session;

  Widget _statusIcon(SourceStatus status) {
    switch (status) {
      case SourceStatus.resolving:
        return const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case SourceStatus.failed:
        return const Icon(Icons.error_outline, size: 16, color: Colors.redAccent);
      case SourceStatus.ready:
        return const Icon(Icons.check_circle_outline, size: 16, color: Colors.greenAccent);
      case SourceStatus.idle:
        return const SizedBox(width: 0, height: 0);
    }
  }

  Future<void> _chooseFile(BuildContext context) async {
    final String? currentId = session.currentId;
    if (currentId == null) {
      return;
    }
    final List<SourceStream> streams = session.streamsOf(currentId);
    final String? choice = await showTrackSheet(
      context,
      title: 'Files',
      selectedId: '${session.streamIndex}',
      options: <TrackOption>[
        for (int i = 0; i < streams.length; i++) TrackOption(id: '$i', label: streams[i].label),
      ],
    );
    final int? index = choice == null ? null : int.tryParse(choice);
    if (index != null) {
      session.selectStream(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (BuildContext context, Widget? child) {
        final String? currentId = session.currentId;
        final int fileCount = currentId == null ? 0 : session.streamsOf(currentId).length;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              for (final SourceProvider provider in session.providers)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Tooltip(
                    message: session.errorOf(provider.id) ?? provider.name,
                    child: ChoiceChip(
                      selected: provider.id == currentId,
                      selectedColor: AppColors.accent,
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          _statusIcon(session.statusOf(provider.id)),
                          const SizedBox(width: 4),
                          Text(provider.name),
                        ],
                      ),
                      onSelected: (bool selected) => session.select(provider.id),
                    ),
                  ),
                ),
              if (fileCount > 1)
                ActionChip(
                  avatar: const Icon(Icons.list, size: 16),
                  label: Text('Files ($fileCount)'),
                  onPressed: () => _chooseFile(context),
                ),
            ],
          ),
        );
      },
    );
  }
}
