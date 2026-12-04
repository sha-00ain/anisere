import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/torrent/application/torrent_providers.dart';
import 'package:anisere/features/torrent/presentation/torrent_play_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Asks for a magnet link, a .torrent URL, or a local .torrent file path.
/// With [media] it also starts playing it.
Future<void> showAddTorrentSheet(BuildContext context, {MediaModel? media}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) => AddTorrentSheet(parentContext: context, media: media),
  );
}

class AddTorrentSheet extends ConsumerStatefulWidget {
  const AddTorrentSheet({super.key, required this.parentContext, this.media});

  final BuildContext parentContext;
  final MediaModel? media;

  @override
  ConsumerState<AddTorrentSheet> createState() => _AddTorrentSheetState();
}

class _AddTorrentSheetState extends ConsumerState<AddTorrentSheet> {
  final TextEditingController _input = TextEditingController();
  bool _localFileMode = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final NavigatorState navigator = Navigator.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(widget.parentContext);
    final MediaModel? media = widget.media;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final TorrentsNotifier notifier = ref.read(torrentsProvider.notifier);
      final int id = _localFileMode
          ? await notifier.addLocalTorrentFile(_input.text)
          : await notifier.addSource(_input.text);
      navigator.pop();
      if (media != null) {
        if (widget.parentContext.mounted) {
          showTorrentPlayDialog(widget.parentContext, torrentId: id, title: media.title);
        }
      } else {
        messenger.showSnackBar(const SnackBar(content: Text('Torrent added.')));
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = describeError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool play = widget.media != null;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            play ? 'Play from a torrent' : 'Add a torrent',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Paste a magnet link, a .torrent URL, or a local .torrent file path. Use it only for '
            'content you have the right to use. The app has no built-in torrent search.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: <Widget>[
              ChoiceChip(
                label: const Text('Magnet / URL'),
                selected: !_localFileMode,
                onSelected: _busy ? null : (_) => setState(() => _localFileMode = false),
              ),
              ChoiceChip(
                label: const Text('Local .torrent file'),
                selected: _localFileMode,
                onSelected: _busy ? null : (_) => setState(() => _localFileMode = true),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _input,
            enabled: !_busy,
            minLines: 1,
            maxLines: 4,
            keyboardType: _localFileMode ? TextInputType.text : TextInputType.url,
            decoration: InputDecoration(
              labelText: _localFileMode
                  ? 'Local .torrent file path'
                  : 'Magnet or .torrent link',
              hintText: _localFileMode ? 'e.g. C:\\Downloads\\video.torrent' : 'magnet:?xt=urn:btih:...',
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
            onChanged: (String value) {
              if (_error != null) {
                setState(() => _error = null);
              }
            },
          ),
          const SizedBox(height: 12),
          if (_busy)
            const LinearProgressIndicator()
          else
            FilledButton.icon(
              onPressed: _submit,
              icon: Icon(play ? Icons.play_arrow : Icons.add),
              label: Text(play ? 'Add and play' : 'Add'),
            ),
        ],
      ),
    );
  }
}
