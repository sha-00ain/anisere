import 'dart:async';
import 'dart:math' as math;

import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/media/presentation/details_screen.dart';
import 'package:anisere/features/media/presentation/widgets/network_poster.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The big banner at the top of Home: a few trending titles with a wide picture, changing by
/// itself every few seconds, with Watch and Details buttons.
class HeroCarousel extends ConsumerStatefulWidget {
  const HeroCarousel({super.key});

  @override
  ConsumerState<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends ConsumerState<HeroCarousel> {
  final PageController _controller = PageController();
  Timer? _timer;
  int _page = 0;

  void _startTimer(int count) {
    _timer?.cancel();
    if (count < 2) {
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 7), (Timer timer) {
      if (!mounted || !_controller.hasClients) {
        return;
      }
      _controller.animateToPage(
        (_page + 1) % count,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;
    final double height = math.min(480, math.max(300, width * 0.46));
    final AsyncValue<List<MediaModel>> items = ref.watch(heroItemsProvider);
    return SizedBox(
      height: height,
      child: items.when(
        loading: () => const ColoredBox(
          color: AppColors.surface,
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (Object error, StackTrace stackTrace) => const SizedBox.shrink(),
        data: (List<MediaModel> list) {
          if (list.isEmpty) {
            return const SizedBox.shrink();
          }
          if (_timer == null) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _startTimer(list.length));
          }
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              PageView.builder(
                controller: _controller,
                itemCount: list.length,
                onPageChanged: (int page) => setState(() => _page = page),
                itemBuilder: (BuildContext context, int index) =>
                    _HeroSlide(media: list[index], wide: width >= 700),
              ),
              Positioned(
                right: 20,
                bottom: 14,
                child: Row(
                  children: <Widget>[
                    for (int i = 0; i < list.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.only(left: 5),
                        width: i == _page ? 22 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: i == _page ? AppColors.accent : Colors.white38,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HeroSlide extends StatelessWidget {
  const _HeroSlide({required this.media, required this.wide});

  final MediaModel media;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final List<String> meta = <String>[
      media.type.label,
      if (media.year != null) '${media.year}',
      if (media.rating > 0) '★ ${media.rating.toStringAsFixed(1)}',
    ];
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        NetworkPoster(url: media.backdropUrl ?? media.posterUrl),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: <Color>[AppColors.background, Color(0x00090B10)],
              stops: <double>[0, 0.75],
            ),
          ),
        ),
        if (wide)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: <Color>[Color(0xE6090B10), Color(0x00090B10)],
                stops: <double>[0, 0.7],
              ),
            ),
          ),
        Positioned(
          left: 20,
          right: wide ? null : 20,
          bottom: 34,
          width: wide ? 520 : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                meta.join('  •  '),
                style: const TextStyle(
                  color: AppColors.accentWarm,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                media.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: wide ? 34 : 24,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                ),
              ),
              if (media.overview.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  media.overview,
                  maxLines: wide ? 3 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFFD0D5DD), fontSize: 13, height: 1.4),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: () => openDetails(context, media),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Watch now'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () => openDetails(context, media),
                    icon: const Icon(Icons.info_outline_rounded, size: 18),
                    label: const Text('Details'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
