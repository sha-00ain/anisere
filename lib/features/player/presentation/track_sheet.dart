import 'package:anisere/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

class TrackOption {
  const TrackOption({required this.id, required this.label});

  final String id;
  final String label;
}

/// Shows a bottom sheet with [options] and returns the id of the chosen one (or null).
Future<String?> showTrackSheet(
  BuildContext context, {
  required String title,
  required List<TrackOption> options,
  required String selectedId,
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.surface,
    builder: (BuildContext sheetContext) {
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                title,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            for (final TrackOption option in options)
              ListTile(
                title: Text(option.label),
                trailing: option.id == selectedId
                    ? const Icon(Icons.check, color: AppColors.accent)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(option.id),
              ),
          ],
        ),
      );
    },
  );
}
