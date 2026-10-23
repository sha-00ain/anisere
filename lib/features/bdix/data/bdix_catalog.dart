import 'dart:convert';

import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:flutter/services.dart';

/// Ports of Emby / Jellyfin web apps. They are not directory listings, so they are skipped.
const Set<int> _unsupportedPorts = <int>{8096, 8920};

/// One address from the built-in list that may be a media file server.
class CatalogCandidate {
  const CatalogCandidate({required this.isp, required this.uri});

  final String isp;
  final Uri uri;

  /// Display name for a server found at this address, e.g. `ACME NET • 10.0.0.5/FTP`.
  String get name {
    final String port = uri.hasPort ? ':${uri.port}' : '';
    final String path = uri.path == '/' ? '' : uri.path.replaceAll(RegExp(r'/$'), '');
    return '$isp • ${uri.host}$port$path';
  }
}

String _cleanIspName(String raw) {
  final String cleaned = raw.replaceAll(RegExp(r'\s+FTP SERVER\s*$', caseSensitive: false), '').trim();
  return cleaned.isEmpty ? 'BDIX' : cleaned;
}

/// Reads the built-in list: `[{"name": "...", "links": ["http://...", ...]}, ...]`.
/// Links are normalised and de-duplicated; non-http(s) links and Emby/Jellyfin ports are dropped.
List<CatalogCandidate> parseCatalog(Object? json) {
  if (json is! List<dynamic>) {
    return const <CatalogCandidate>[];
  }
  final Set<String> seen = <String>{};
  final List<CatalogCandidate> result = <CatalogCandidate>[];
  for (final Object? entry in json) {
    if (entry is! Map<String, dynamic>) {
      continue;
    }
    final Object? links = entry['links'];
    if (links is! List<dynamic>) {
      continue;
    }
    final Object? rawName = entry['name'];
    final String isp = _cleanIspName(rawName is String ? rawName : '');
    for (final Object? link in links) {
      if (link is! String) {
        continue;
      }
      final String? normalized = normalizeBaseUrl(link);
      if (normalized == null || !seen.add(normalized)) {
        continue;
      }
      final Uri uri = Uri.parse(normalized);
      if (uri.hasPort && _unsupportedPorts.contains(uri.port)) {
        continue;
      }
      result.add(CatalogCandidate(isp: isp, uri: uri));
    }
  }
  return result;
}

/// Loads `assets/bdix_catalog.json`. Empty when missing or broken.
Future<List<CatalogCandidate>> loadCatalog() async {
  try {
    final String raw = await rootBundle.loadString('assets/bdix_catalog.json');
    return parseCatalog(jsonDecode(raw));
  } catch (_) {
    return const <CatalogCandidate>[];
  }
}
