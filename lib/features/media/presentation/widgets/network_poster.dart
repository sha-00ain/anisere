import 'dart:io';

import 'package:anisere/core/cache/image_cache_providers.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A poster or backdrop. The image is kept on disk (see `ImageDiskCache`) and decoded at the size
/// it is shown, which saves data and memory. A neutral placeholder shows while it loads, when it
/// is missing, and when it fails.
class NetworkPoster extends ConsumerStatefulWidget {
  const NetworkPoster({super.key, required this.url, this.fit = BoxFit.cover});

  final String? url;
  final BoxFit fit;

  @override
  ConsumerState<NetworkPoster> createState() => _NetworkPosterState();
}

class _NetworkPosterState extends ConsumerState<NetworkPoster> {
  Future<File?>? _file;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(NetworkPoster oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _load();
    }
  }

  void _load() {
    final String? url = widget.url;
    _file = (url == null || url.isEmpty) ? null : ref.read(imageDiskCacheProvider).fetch(url);
  }

  @override
  Widget build(BuildContext context) {
    final String? url = widget.url;
    final Future<File?>? future = _file;
    if (url == null || url.isEmpty || future == null) {
      return const _PosterPlaceholder();
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double ratio = MediaQuery.of(context).devicePixelRatio;
        final int? cacheWidth = constraints.maxWidth.isFinite
            ? (constraints.maxWidth * ratio).ceil().clamp(64, 1600).toInt()
            : null;
        return FutureBuilder<File?>(
          future: future,
          builder: (BuildContext context, AsyncSnapshot<File?> snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const _PosterPlaceholder();
            }
            final File? file = snapshot.data;
            if (file == null) {
              // The disk cache could not provide it: let Flutter load it from the network.
              return Image.network(
                url,
                fit: widget.fit,
                cacheWidth: cacheWidth,
                errorBuilder: (BuildContext context, Object error, StackTrace? stackTrace) =>
                    const _PosterPlaceholder(),
                loadingBuilder: (BuildContext context, Widget child, ImageChunkEvent? progress) =>
                    progress == null ? child : const _PosterPlaceholder(),
              );
            }
            return Image.file(
              file,
              fit: widget.fit,
              cacheWidth: cacheWidth,
              gaplessPlayback: true,
              errorBuilder: (BuildContext context, Object error, StackTrace? stackTrace) =>
                  const _PosterPlaceholder(),
              frameBuilder: (BuildContext context, Widget child, int? frame, bool syncLoaded) {
                if (syncLoaded) {
                  return child;
                }
                return AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: child,
                );
              },
            );
          },
        );
      },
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
