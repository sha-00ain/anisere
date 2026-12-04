import 'package:anisere/core/config/tmdb_key_store.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Asks for a TMDB API key and saves it. Movies, TV series and dramas need it.
Future<void> showTmdbKeyDialog(BuildContext context, WidgetRef ref) async {
  final TextEditingController controller =
      TextEditingController(text: ref.read(tmdbApiKeyProvider));
  final String? value = await showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: const Text('TMDB API key'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            '1. Make a free account on themoviedb.org.\n'
            '2. Open Settings > API and request a Developer key.\n'
            '3. Copy the "API Key" (the short one, not the long Read Access Token) and paste it here.',
            style: TextStyle(color: AppColors.textSecondary, height: 1.4, fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'API key (v3)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(controller.text),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (value != null) {
    await ref.read(tmdbApiKeyProvider.notifier).save(value);
  }
}

/// A banner shown while no TMDB key is set.
class TmdbKeyBanner extends ConsumerWidget {
  const TmdbKeyBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(tmdbApiKeyProvider).isNotEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.accentWarm.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.accentWarm.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.key_rounded, size: 18, color: AppColors.accentWarm),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Movies, series and dramas need a free TMDB key.',
              style: TextStyle(fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: () => showTmdbKeyDialog(context, ref),
            child: const Text('Add key'),
          ),
        ],
      ),
    );
  }
}
