import 'package:anisere/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Network image with a neutral placeholder for missing, loading and failed images.
class NetworkPoster extends StatelessWidget {
  const NetworkPoster({super.key, required this.url, this.fit = BoxFit.cover});

  final String? url;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final String? imageUrl = url;
    if (imageUrl == null || imageUrl.isEmpty) {
      return const _PosterPlaceholder();
    }
    return Image.network(
      imageUrl,
      fit: fit,
      errorBuilder: (BuildContext context, Object error, StackTrace? stackTrace) =>
          const _PosterPlaceholder(),
      loadingBuilder: (BuildContext context, Widget child, ImageChunkEvent? progress) =>
          progress == null ? child : const _PosterPlaceholder(),
    );
  }
}

class _PosterPlaceholder extends StatelessWidget {
  const _PosterPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppColors.surface,
      child: Center(
        child: Icon(Icons.movie_outlined, color: AppColors.textSecondary),
      ),
    );
  }
}
