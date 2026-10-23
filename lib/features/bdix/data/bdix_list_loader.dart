import 'dart:convert';

import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/network/http_helpers.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// Servers shipped with the app (`assets/bdix_servers.json`). Empty when missing or broken.
Future<List<BdixServer>> loadSeedServers() async {
  try {
    final String raw = await rootBundle.loadString('assets/bdix_servers.json');
    return parseServerList(jsonDecode(raw), origin: BdixOrigin.seed);
  } catch (_) {
    return const <BdixServer>[];
  }
}

/// Downloads a server list (`{"servers": [...]}`) from [url].
Future<List<BdixServer>> fetchRemoteServerList(http.Client client, String url) async {
  final Uri? uri = Uri.tryParse(url.trim());
  if (uri == null || uri.host.isEmpty || (uri.scheme != 'http' && uri.scheme != 'https')) {
    throw const ApiException('Enter a valid http(s) link.');
  }
  final Map<String, dynamic> json = await getJson(client, uri);
  final List<BdixServer> servers = parseServerList(json, origin: BdixOrigin.imported);
  if (servers.isEmpty) {
    throw const ApiException('No usable servers found in that list.');
  }
  return servers;
}
