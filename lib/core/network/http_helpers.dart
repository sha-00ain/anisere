import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anisere/core/network/api_exception.dart';
import 'package:http/http.dart' as http;

const Duration _requestTimeout = Duration(seconds: 20);

/// GET [uri] and decode the JSON object in the response.
Future<Map<String, dynamic>> getJson(
  http.Client client,
  Uri uri, {
  Map<String, String> headers = const <String, String>{},
}) async {
  final Object? decoded = await _send(
    () => client.get(uri, headers: <String, String>{'Accept': 'application/json', ...headers}),
  );
  if (decoded is! Map<String, dynamic>) {
    throw const ApiException('Unexpected response from the server.');
  }
  return decoded;
}

/// GET [uri] and decode the JSON array in the response.
Future<List<dynamic>> getJsonList(
  http.Client client,
  Uri uri, {
  Map<String, String> headers = const <String, String>{},
}) async {
  final Object? decoded = await _send(
    () => client.get(uri, headers: <String, String>{'Accept': 'application/json', ...headers}),
  );
  if (decoded is! List<dynamic>) {
    throw const ApiException('Unexpected response from the server.');
  }
  return decoded;
}

/// POST [body] as JSON to [uri] and decode the JSON object in the response.
Future<Map<String, dynamic>> postJson(
  http.Client client,
  Uri uri,
  Map<String, Object?> body, {
  Map<String, String> headers = const <String, String>{},
}) async {
  final Object? decoded = await _send(
    () => client.post(
      uri,
      headers: <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        ...headers,
      },
      body: jsonEncode(body),
    ),
  );
  if (decoded is! Map<String, dynamic>) {
    throw const ApiException('Unexpected response from the server.');
  }
  return decoded;
}

Future<Object?> _send(Future<http.Response> Function() request) async {
  final http.Response response;
  try {
    response = await request().timeout(_requestTimeout);
  } on TimeoutException {
    throw const ApiException('The request timed out. Check your connection.');
  } on SocketException {
    throw const ApiException('No internet connection.');
  } on http.ClientException {
    throw const ApiException('Network error. Check your connection.');
  }

  // Always decode the raw bytes as UTF-8 (Japanese titles must not be garbled).
  final String text = utf8.decode(response.bodyBytes, allowMalformed: true);

  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw ApiException(
      _extractMessage(text) ?? 'Server error (${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }

  try {
    return jsonDecode(text);
  } on FormatException {
    throw const ApiException('Unexpected response from the server.');
  }
}

String? _extractMessage(String body) {
  try {
    final Object? data = jsonDecode(body);
    if (data is Map<String, dynamic>) {
      final Object? errors = data['errors'];
      if (errors is List<dynamic> && errors.isNotEmpty) {
        final Object? first = errors.first;
        if (first is Map<String, dynamic>) {
          final Object? message = first['message'] ?? first['detail'] ?? first['title'];
          if (message != null) {
            return message.toString();
          }
        }
      }
      final Object? statusMessage = data['status_message'] ?? data['message'];
      if (statusMessage != null) {
        return statusMessage.toString();
      }
    }
  } on FormatException {
    return null;
  }
  return null;
}

/// GET [uri] and return at most [maxBytes] of the body as text, or null when the status is not
/// 200. Stops downloading early, so big directory pages cost little. Throws on network errors.
Future<String?> fetchTextPrefix(
  http.Client client,
  Uri uri, {
  int maxBytes = 8192,
  Map<String, String> headers = const <String, String>{},
}) async {
  final http.Request request = http.Request('GET', uri)..headers.addAll(headers);
  final http.StreamedResponse response = await client.send(request);
  if (response.statusCode != 200) {
    await response.stream.listen(null).cancel();
    return null;
  }
  final BytesBuilder builder = BytesBuilder(copy: false);
  await for (final List<int> chunk in response.stream) {
    builder.add(chunk);
    if (builder.length >= maxBytes) {
      break;
    }
  }
  final Uint8List all = builder.takeBytes();
  final List<int> bytes = all.length > maxBytes ? all.sublist(0, maxBytes) : all;
  return utf8.decode(bytes, allowMalformed: true);
}
