import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/downloads/application/download_providers.dart';
import 'package:anisere/features/downloads/data/download_manager.dart';
import 'package:anisere/features/downloads/domain/download_task.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/player/domain/playback_source.dart';
import 'package:anisere/features/sources/application/source_providers.dart';
import 'package:anisere/features/sources/application/unified_provider_engine.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shows available downloadable streams (and real quality options exposed by sources)
/// for [media] and enqueues the selected download into [DownloadManager].
Future<void> showDownloadOptionsSheet(
  BuildContext context,
  MediaModel media, {
  List<SourceStream>? preResolvedStreams,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _DownloadOptionsSheet(
      media: media,
      preResolvedStreams: preResolvedStreams,
    ),
  );
}

class _DownloadOptionsSheet extends ConsumerStatefulWidget {
  const _DownloadOptionsSheet({
    required this.media,
    this.preResolvedStreams,
  });

  final MediaModel media;
  final List<SourceStream>? preResolvedStreams;

  @override
  ConsumerState<_DownloadOptionsSheet> createState() => _DownloadOptionsSheetState();
}

class _DownloadOptionsSheetState extends ConsumerState<_DownloadOptionsSheet> {
  final TextEditingController _manualUrl = TextEditingController();
  bool _loading = true;
  String? _error;
  List<SourceStream> _streams = const <SourceStream>[];
  DownloadPriority _priority = DownloadPriority.normal;

  @override
  void initState() {
    super.initState();
    _loadStreams();
  }

  @override
  void dispose() {
    _manualUrl.dispose();
    super.dispose();
  }

  Future<void> _loadStreams() async {
    if (widget.preResolvedStreams != null) {
      setState(() {
        _streams = widget.preResolvedStreams!
            .where((SourceStream s) => !s.isEmbed)
            .toList(growable: false);
        _loading = false;
      });
      return;
    }

    try {
      final UnifiedProviderEngine engine = await ref.read(unifiedProviderEngineProvider.future);
      final List<SourceStream> found = await engine.searchAll(widget.media);
      if (!mounted) return;
      setState(() {
        _streams = found.where((SourceStream s) => !s.isEmbed).toList(growable: false);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _startDownload({
    required String url,
    required String label,
    Map<String, String> headers = const <String, String>{},
    String? quality,
    String? format,
    List<String> subtitleUrls = const <String>[],
  }) async {
    final DownloadManager manager = ref.read(downloadManagerProvider);
    final DownloadTask? existing = manager.findDuplicate(url, quality: quality);

    final List<ExternalSubtitle> subs = <ExternalSubtitle>[
      for (int i = 0; i < subtitleUrls.length; i++)
        ExternalSubtitle(url: subtitleUrls[i], label: 'Subtitle ${i + 1}'),
    ];

    final bool isBdix = label.toLowerCase().contains('bdix') ||
        (headers['Referer']?.contains('http://') ?? false);

    final DownloadTask task = await manager.enqueue(
      url: url,
      title: widget.media.title,
      posterUrl: widget.media.posterUrl,
      headers: headers,
      quality: quality,
      format: format,
      priority: _priority,
      sourceType: isBdix ? DownloadSourceType.bdix : DownloadSourceType.http,
      mediaId: widget.media.uid,
      mediaType: widget.media.type.name,
      seasonNumber: widget.media.seasonNumber,
      episodeNumber: widget.media.episodeNumber,
      subtitles: subs,
    );

    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          existing != null
              ? 'Already in Downloads: ${task.title}'
              : 'Added to Downloads: ${task.title}',
        ),
      ),
    );
  }

  Future<void> _submitManualUrl() async {
    final PlaybackSource? parsed = PlaybackSource.tryParse(
      url: _manualUrl.text,
      title: widget.media.title,
    );
    if (parsed == null) {
      setState(() => _error = 'Enter a valid http(s) direct stream URL.');
      return;
    }
    await _startDownload(url: parsed.url, label: 'Direct link', headers: parsed.headers);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'Download • ${widget.media.title}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                const Text('Priority:', style: TextStyle(color: AppColors.textSecondary)),
                const SizedBox(width: 10),
                for (final DownloadPriority p in DownloadPriority.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(p.label),
                      selected: _priority == p,
                      onSelected: (_) => setState(() => _priority = p),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  children: <Widget>[
                    SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 12),
                    Text('Checking direct downloadable sources...'),
                  ],
                ),
              )
            else if (_streams.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'No direct downloadable streams were returned by active sources. '
                  'Embedded web players cannot be downloaded directly; you can paste a direct '
                  'video URL below.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
              )
            else ...<Widget>[
              const Text(
                'Available options',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 6),
              for (final SourceStream stream in _streams)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.download_for_offline_outlined),
                  title: Text(stream.label, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    <String>[
                      if (stream.quality != null) stream.quality!,
                      if (stream.format != null) stream.format!,
                      if (stream.subtitles.isNotEmpty) '${stream.subtitles.length} sub(s)',
                    ].join(' • ').ifEmpty('Direct stream'),
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                  trailing: const Icon(Icons.download),
                  onTap: () => _startDownload(
                    url: stream.url,
                    label: stream.label,
                    headers: stream.headers,
                    quality: stream.quality,
                    format: stream.format,
                    subtitleUrls: stream.subtitles,
                  ),
                ),
              const Divider(),
            ],
            if (_error != null) ...<Widget>[
              Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              const SizedBox(height: 8),
            ],
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _manualUrl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Direct media URL (optional)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _submitManualUrl,
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
