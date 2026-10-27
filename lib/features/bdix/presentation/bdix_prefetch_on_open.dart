import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// An invisible widget: when it appears it starts looking for [media] on the BDIX servers in the
/// background, so that Watch is fast.
class BdixPrefetchOnOpen extends ConsumerStatefulWidget {
  const BdixPrefetchOnOpen({super.key, required this.media});

  final MediaModel media;

  @override
  ConsumerState<BdixPrefetchOnOpen> createState() => _BdixPrefetchOnOpenState();
}

class _BdixPrefetchOnOpenState extends ConsumerState<BdixPrefetchOnOpen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((Duration timeStamp) {
      if (mounted) {
        ref.read(bdixPrefetcherProvider).prefetch(widget.media);
      }
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
