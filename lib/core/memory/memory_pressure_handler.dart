import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Frees memory when the system asks for it: decoded images and the BDIX folder listings,
/// search answers and logins (they are downloaded again when needed).
class MemoryPressureHandler extends ConsumerStatefulWidget {
  const MemoryPressureHandler({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<MemoryPressureHandler> createState() => _MemoryPressureHandlerState();
}

class _MemoryPressureHandlerState extends ConsumerState<MemoryPressureHandler>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didHaveMemoryPressure() {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    ref.read(bdixSearcherProvider).clearCache();
    ref.read(bdixPrefetcherProvider).clear();
    ref.read(bdixMediaSearcherProvider).clearSessions();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
