import 'dart:io';

import 'package:anisere/core/cache/image_disk_cache.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The poster and backdrop cache. It lives in the system temporary folder, which Android treats
/// as the app's cache folder.
final Provider<ImageDiskCache> imageDiskCacheProvider = Provider<ImageDiskCache>((Ref ref) {
  return ImageDiskCache(
    client: ref.watch(httpClientProvider),
    directory: Directory('${Directory.systemTemp.path}${Platform.pathSeparator}anisere_images'),
  );
});
