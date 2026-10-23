import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/player/domain/playback_source.dart';
import 'package:anisere/features/player/presentation/player_screen.dart';
import 'package:flutter/material.dart';

/// Temporary entry point to the player until online providers, BDIX and torrents exist:
/// paste a direct stream link or pick a public test stream.
Future<void> showStreamPicker(BuildContext context, MediaModel media) {
  final NavigatorState navigator = Navigator.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) =>
        _StreamPickerSheet(media: media, navigator: navigator),
  );
}

class _StreamPickerSheet extends StatefulWidget {
  const _StreamPickerSheet({required this.media, required this.navigator});

  final MediaModel media;
  final NavigatorState navigator;

  @override
  State<_StreamPickerSheet> createState() => _StreamPickerSheetState();
}

class _StreamPickerSheetState extends State<_StreamPickerSheet> {
  final TextEditingController _url = TextEditingController();
  final TextEditingController _referer = TextEditingController();
  final TextEditingController _userAgent = TextEditingController();
  String? _urlError;

  @override
  void dispose() {
    _url.dispose();
    _referer.dispose();
    _userAgent.dispose();
    super.dispose();
  }

  void _play(PlaybackSource source) {
    widget.navigator.pop();
    widget.navigator.push(
      MaterialPageRoute<void>(
        builder: (BuildContext routeContext) => PlayerScreen(source: source),
      ),
    );
  }

  void _submit() {
    final PlaybackSource? source = PlaybackSource.tryParse(
      url: _url.text,
      title: widget.media.title,
      referer: _referer.text,
      userAgent: _userAgent.text,
    );
    if (source == null) {
      setState(() => _urlError = 'Enter a valid http(s) link.');
      return;
    }
    _play(source);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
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
          const Text(
            'Play a stream',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Paste a direct .m3u8 or .mp4 link. Provider search comes in a later phase.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: 'Stream URL',
              errorText: _urlError,
              border: const OutlineInputBorder(),
            ),
            onChanged: (String value) {
              if (_urlError != null) {
                setState(() => _urlError = null);
              }
            },
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _referer,
            decoration: const InputDecoration(
              labelText: 'Referer (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _userAgent,
            decoration: const InputDecoration(
              labelText: 'User-Agent (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _submit,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Play'),
          ),
          const SizedBox(height: 16),
          const Text(
            'Test streams',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          for (final PlaybackSource sample in sampleStreams)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.play_circle_outline),
              title: Text(sample.title),
              onTap: () => _play(
                PlaybackSource(url: sample.url, title: widget.media.title),
              ),
            ),
        ],
      ),
    );
  }
}
