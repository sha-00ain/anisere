import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:anisere/core/network/api_exception.dart';
import 'package:http/http.dart' as http;

const int _maxTorrentBytes = 8 * 1024 * 1024;

/// Downloads a `.torrent` file into a temporary folder and returns its path.
Future<String> downloadTorrentFile(http.Client client, Uri uri) async {
  final http.Response response;
  try {
    response = await client.get(uri).timeout(const Duration(seconds: 20));
  } on TimeoutException {
    throw const ApiException('Downloading the .torrent file timed out.');
  } on SocketException {
    throw const ApiException('No internet connection.');
  } on http.ClientException {
    throw const ApiException('Could not download the .torrent file.');
  }
  if (response.statusCode != 200) {
    throw ApiException('Could not download the .torrent file (HTTP ${response.statusCode}).');
  }
  final Uint8List bytes = response.bodyBytes;
  // A .torrent file is a bencoded dictionary, which always starts with "d".
  if (bytes.isEmpty || bytes.length > _maxTorrentBytes || bytes.first != 0x64) {
    throw const ApiException('That link is not a valid .torrent file.');
  }
  final Directory folder = await Directory.systemTemp.createTemp('anisere_torrent_');
  final File file = File('${folder.path}${Platform.pathSeparator}download.torrent');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
