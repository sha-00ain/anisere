import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/bdix/domain/bdix_probe_result.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/player/domain/playback_source.dart';
import 'package:anisere/features/player/presentation/player_screen.dart';
import 'package:anisere/features/player/presentation/stream_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Looks for [media] on the BDIX servers (fastest first). When nothing is found it closes
/// itself and opens the online stream picker instead.
Future<void> showBdixSources(BuildContext context, MediaModel media) {
  final NavigatorState navigator = Navigator.of(context);
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) => _BdixSourcesSheet(
      media: media,
      parentContext: context,
      navigator: navigator,
      messenger: messenger,
    ),
  );
}

class _BdixSourcesSheet extends ConsumerStatefulWidget {
  const _BdixSourcesSheet({
    required this.media,
    required this.parentContext,
    required this.navigator,
    required this.messenger,
  });

  final MediaModel media;
  final BuildContext parentContext;
  final NavigatorState navigator;
  final ScaffoldMessengerState messenger;

  @override
  ConsumerState<_BdixSourcesSheet> createState() => _BdixSourcesSheetState();
}

class _BdixSourcesSheetState extends ConsumerState<_BdixSourcesSheet> {
  static const int _maxShown = 200;

  BdixRouteResult? _result;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      await ref.read(bdixHealthProvider.notifier).ensureFresh();
      if (!mounted) {
        return;
      }
      final List<BdixServer> servers = await ref.read(bdixServersProvider.future);
      if (!mounted) {
        return;
      }
      final Map<String, BdixProbeResult> health = ref.read(bdixHealthProvider).results;
      final MediaModel media = widget.media;
      final BdixRouteResult result = await ref.read(bdixRouterProvider).route(
            servers: servers,
            health: health,
            titles: <String>[media.title, ...media.altTitles],
            year: media.year,
          );
      if (!mounted) {
        return;
      }
      if (result.useFallback) {
        _fallback(result);
        return;
      }
      setState(() => _result = result);
    } catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    }
  }

  void _fallback(BdixRouteResult result) {
    final String reason = result.fallbackReason?.message ?? 'BDIX is not available.';
    widget.navigator.pop();
    widget.messenger.showSnackBar(
      SnackBar(content: Text('$reason Using online streaming instead.')),
    );
    if (widget.parentContext.mounted) {
      showStreamPicker(widget.parentContext, widget.media);
    }
  }

  void _useOnline() {
    widget.navigator.pop();
    if (widget.parentContext.mounted) {
      showStreamPicker(widget.parentContext, widget.media);
    }
  }

  void _play(BdixMatch match) {
    widget.navigator.pop();
    widget.navigator.push(
      MaterialPageRoute<void>(
        builder: (BuildContext routeContext) => PlayerScreen(
          source: PlaybackSource(
            url: match.url,
            title: '${widget.media.title} • ${match.fileName}',
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final BdixRouteResult? result = _result;
    final Object? error = _error;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'BDIX sources',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (error != null) ...<Widget>[
              Text('Could not check BDIX: ${describeError(error)}'),
              const SizedBox(height: 12),
              FilledButton(onPressed: _useOnline, child: const Text('Use online stream')),
            ] else if (result == null)
              const Row(
                children: <Widget>[
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 12),
                  Text('Checking BDIX servers...'),
                ],
              )
            else ...<Widget>[
              Text(
                '${result.matches.length} file(s) on ${result.reachableServers} of '
                '${result.checkedServers} server(s)',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: result.matches.length > _maxShown ? _maxShown : result.matches.length,
                  itemBuilder: (BuildContext context, int index) {
                    final BdixMatch match = result.matches[index];
                    final int? ms = match.latencyMs;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.play_circle_outline),
                      title: Text(match.fileName, maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${match.server.name}${ms == null ? '' : ' • $ms ms'}\n${match.label}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => _play(match),
                    );
                  },
                ),
              ),
              TextButton(
                onPressed: _useOnline,
                child: const Text('Use online stream instead'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
