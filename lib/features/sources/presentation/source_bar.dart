import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/player/presentation/track_sheet.dart';
import 'package:anisere/features/sources/application/source_session.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter/material.dart';

/// Every source of a title as buttons under the player, in two rows like the reference watch
/// page: SERVERS (embedded players, ready at once) and LIBRARY (sources that search a server,
/// like BDIX). The playing source is highlighted; tapping another one switches to it. A Files
/// button appears when the current source has several files or episodes.
class SourceBar extends StatelessWidget {
  const SourceBar({super.key, required this.session, this.onDownload});

  final SourceSession session;
  final VoidCallback? onDownload;

  Future<void> _chooseFile(BuildContext context) async {
    final String? currentId = session.currentId;
    if (currentId == null) {
      return;
    }
    final List<SourceStream> streams = session.streamsOf(currentId);
    final String? choice = await showTrackSheet(
      context,
      title: 'Files',
      selectedId: '${session.streamIndex}',
      options: <TrackOption>[
        for (int i = 0; i < streams.length; i++) TrackOption(id: '$i', label: streams[i].label),
      ],
    );
    final int? index = choice == null ? null : int.tryParse(choice);
    if (index != null) {
      session.selectStream(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (BuildContext context, Widget? child) {
        final String? currentId = session.currentId;
        final int fileCount = currentId == null ? 0 : session.streamsOf(currentId).length;
        final List<SourceProvider> servers = session.providers
            .where((SourceProvider p) => p.instant && !p.manualOnly)
            .toList();
        final List<SourceProvider> library = session.providers
            .where((SourceProvider p) => !p.instant && !p.manualOnly)
            .toList();
        final List<SourceProvider> web =
            session.providers.where((SourceProvider p) => p.manualOnly).toList();
        final List<String> audios = currentId == null
            ? const <String>[]
            : <String>{
                for (final SourceStream s in session.streamsOf(currentId))
                  if (s.audio != null) s.audio!,
              }.toList();
        final bool showDownload = onDownload != null &&
            session.currentStream != null &&
            !session.currentStream!.isEmbed;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (audios.length > 1)
              _AudioRow(audios: audios, session: session),
            if (servers.isNotEmpty)
              _SourceRow(
                label: 'SERVERS',
                icon: Icons.play_circle_outline,
                providers: servers,
                session: session,
              ),
            if (library.isNotEmpty)
              _SourceRow(
                label: 'LIBRARY',
                icon: Icons.dns_outlined,
                providers: library,
                session: session,
              ),
            if (web.isNotEmpty)
              _SourceRow(
                label: 'WEBSITES',
                icon: Icons.public,
                providers: web,
                session: session,
              ),
            for (final SourceProvider provider in session.providers)
              if (!provider.instant &&
                  session.statusOf(provider.id) == SourceStatus.failed &&
                  session.errorOf(provider.id) != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '${provider.name}: ${session.errorOf(provider.id)}',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                  ),
                ),
            if (fileCount > 1 || showDownload)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    if (fileCount > 1)
                      ActionChip(
                        avatar: const Icon(Icons.list, size: 16),
                        label: Text('Files ($fileCount)'),
                        onPressed: () => _chooseFile(context),
                      ),
                    if (showDownload)
                      ActionChip(
                        avatar: const Icon(Icons.download_outlined, size: 16),
                        label: const Text('Download'),
                        onPressed: onDownload,
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The text of an audio button: SUB, DUB, DUAL AUDIO, HINDI, ...
String audioLabel(String audio) => audio == 'dual' ? 'DUAL AUDIO' : audio.toUpperCase();

/// SUB / DUB switch of the playing source (shown only when the source has both).
class _AudioRow extends StatelessWidget {
  const _AudioRow({required this.audios, required this.session});

  final List<String> audios;
  final SourceSession session;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SizedBox(
            width: 124,
            child: Padding(
              padding: EdgeInsets.only(top: 9),
              child: Row(
                children: <Widget>[
                  Icon(Icons.closed_caption_outlined, size: 16, color: AppColors.textSecondary),
                  SizedBox(width: 6),
                  Text(
                    'AUDIO',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final String audio in audios)
                  _Pill(
                    label: audioLabel(audio),
                    selected: session.currentAudio == audio,
                    onTap: () => session.selectAudio(audio),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.accent : AppColors.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: selected ? AppColors.accent : AppColors.outline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

/// One labelled row of source buttons that wraps onto more lines on a narrow screen.
class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.label,
    required this.icon,
    required this.providers,
    required this.session,
  });

  final String label;
  final IconData icon;
  final List<SourceProvider> providers;
  final SourceSession session;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 124,
            child: Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Row(
                children: <Widget>[
                  Icon(icon, size: 16, color: AppColors.textSecondary),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final SourceProvider provider in providers)
                  _SourceChip(provider: provider, session: session),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceChip extends StatelessWidget {
  const _SourceChip({required this.provider, required this.session});

  final SourceProvider provider;
  final SourceSession session;

  Widget? _statusIcon(SourceStatus status, bool selected) {
    switch (status) {
      case SourceStatus.resolving:
        return const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case SourceStatus.failed:
        return const Icon(Icons.error_outline, size: 16, color: AppColors.accentWarm);
      case SourceStatus.ready:
        return provider.instant || selected
            ? null
            : const Icon(Icons.check_circle_outline, size: 16, color: Colors.greenAccent);
      case SourceStatus.idle:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool selected = provider.id == session.currentId;
    final SourceStatus status = session.statusOf(provider.id);
    final Widget? statusIcon = _statusIcon(status, selected);
    final Widget chip = Material(
      color: selected ? AppColors.accent : AppColors.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: selected ? AppColors.accent : AppColors.outline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => session.select(provider.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (statusIcon != null) ...<Widget>[statusIcon, const SizedBox(width: 6)],
              Text(
                provider.name,
                style: TextStyle(
                  color: selected ? Colors.white : AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // The reason a source failed is shown on hover or long press, only for a failed source.
    final String? error = status == SourceStatus.failed ? session.errorOf(provider.id) : null;
    return error == null ? chip : Tooltip(message: error, child: chip);
  }
}
