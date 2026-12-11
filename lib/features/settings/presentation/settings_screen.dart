import 'package:anisere/core/cache/image_cache_providers.dart';
import 'package:anisere/core/cache/image_disk_cache.dart';
import 'package:anisere/core/config/app_config.dart';
import 'package:anisere/core/config/tmdb_key_store.dart';
import 'package:anisere/core/widgets/tmdb_key_dialog.dart';
import 'package:anisere/core/diagnostics/app_log.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/core/utils/format_bytes.dart';
import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/downloads/presentation/downloads_screen.dart';
import 'package:anisere/features/sources/presentation/provider_directory_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// App version, cache sizes and the error log.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late Future<int> _imageBytes;

  @override
  void initState() {
    super.initState();
    _imageBytes = ref.read(imageDiskCacheProvider).sizeOnDisk();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _clearImages() async {
    final ImageDiskCache cache = ref.read(imageDiskCacheProvider);
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    final int freed = await cache.clear();
    if (!mounted) {
      return;
    }
    setState(() {
      _imageBytes = cache.sizeOnDisk();
    });
    _toast('Freed ${formatBytes(freed)}.');
  }

  void _clearBdix() {
    ref.read(bdixSearcherProvider).clearCache();
    ref.read(bdixPrefetcherProvider).clear();
    ref.read(bdixMediaSearcherProvider).clearSessions();
    _toast('BDIX caches cleared.');
  }

  Future<void> _copyLog() async {
    await Clipboard.setData(ClipboardData(text: AppLog.fullText));
    if (mounted) {
      _toast('Log copied.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final int entries = AppLog.lines.length;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: <Widget>[
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Version'),
            subtitle: const Text(AppConfig.appVersion),
          ),
          ListTile(
            leading: const Icon(Icons.key_rounded),
            title: const Text('TMDB API key'),
            subtitle: Text(
              ref.watch(tmdbApiKeyProvider).isEmpty ? 'Not set: movies, series and dramas will not load' : 'Set',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            trailing: TextButton(
              onPressed: () => showTmdbKeyDialog(context, ref),
              child: Text(ref.watch(tmdbApiKeyProvider).isEmpty ? 'Add' : 'Change'),
            ),
          ),
          const Divider(height: 1),
          FutureBuilder<int>(
            future: _imageBytes,
            builder: (BuildContext context, AsyncSnapshot<int> snapshot) {
              final int? bytes = snapshot.data;
              return ListTile(
                leading: const Icon(Icons.image_outlined),
                title: const Text('Image cache'),
                subtitle: Text(
                  bytes == null ? 'Checking...' : '${formatBytes(bytes)} on disk',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                trailing: TextButton(onPressed: _clearImages, child: const Text('Clear')),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: const Text('BDIX caches'),
            subtitle: const Text(
              'Folder listings, search answers and logins',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            trailing: TextButton(onPressed: _clearBdix, child: const Text('Clear')),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.hub_outlined),
            title: const Text('Provider integrations'),
            subtitle: const Text('Playable embeds, API references and live TV sources'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProviderDirectoryScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.download_for_offline_outlined),
            title: const Text('Downloads & offline storage'),
            subtitle: const Text('Queue, offline library, folder and concurrency'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DownloadsScreen())),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('Error log'),
            subtitle: Text(
              '$entries ${entries == 1 ? 'entry' : 'entries'}',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextButton(onPressed: entries == 0 ? null : _copyLog, child: const Text('Copy')),
                TextButton(
                  onPressed: entries == 0
                      ? null
                      : () {
                          AppLog.clear();
                          setState(() {});
                        },
                  child: const Text('Clear'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
