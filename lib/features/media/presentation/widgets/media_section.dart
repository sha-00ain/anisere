import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/core/widgets/error_view.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/media/presentation/widgets/media_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A titled horizontal carousel that handles loading, error and empty states.
class MediaSection extends StatelessWidget {
  const MediaSection({
    super.key,
    required this.title,
    required this.items,
    required this.onRetry,
    required this.onTap,
  });

  final String title;
  final AsyncValue<List<MediaModel>> items;
  final VoidCallback onRetry;
  final void Function(MediaModel media) onTap;

  static const double _height = 290;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
          child: Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        SizedBox(
          height: _height,
          child: items.when(
            data: (List<MediaModel> list) {
              if (list.isEmpty) {
                return const Center(
                  child: Text(
                    'Nothing found.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                );
              }
              return ListView.separated(
                scrollDirection: Axis.horizontal,
                // Cards that scroll far out of view are released, near ones are prepared.
                addAutomaticKeepAlives: false,
                cacheExtent: 300,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: list.length,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(width: 12),
                itemBuilder: (BuildContext context, int index) {
                  final MediaModel media = list[index];
                  return MediaCard(media: media, onTap: () => onTap(media));
                },
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (Object error, StackTrace stackTrace) =>
                ErrorView(message: describeError(error), onRetry: onRetry),
          ),
        ),
      ],
    );
  }
}
