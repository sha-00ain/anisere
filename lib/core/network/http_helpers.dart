import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anisere/core/network/api_exception.dart';
import 'package:http/http.dart' as http;

const Duration _requestTimeout = Duration(seconds: 20);

/// GET [uri] and decode the JSON object in the response.
Future<Map<String, dynamic>> getJson(http.Client client, Uri uri) {
  return _send(
    () => client.get(uri, headers: const <String, String>{'Accept': 'application/json'}),
  );
}

/// POST [body] as JSON to [uri] and decode the JSON object in the response.
Future<Map<String, dynamic>> postJson(
  http.Client client,
  Uri uri,
  Map<String, Object?> body,
) {
  return _send(
    () => client.post(
      uri,
      headers: const <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode(body),
    ),
  );
}

Future<Map<String, dynamic>> _send(Future<http.Response> Function() request) async {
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

  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    throw const ApiException('Unexpected response from the server.');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const ApiException('Unexpected response from the server.');
  }
  return decoded;
}

String? _extractMessage(String body) {
  try {
    final Object? data = jsonDecode(body);
    if (data is Map<String, dynamic>) {
      final Object? errors = data['errors'];
      if (errors is List<dynamic> && errors.isNotEmpty) {
        final Object? first = errors.first;
        if (first is Map<String, dynamic> && first['message'] != null) {
          return first['message'].toString();
        }
      }
      final Object? statusMessage = data['status_message'];
      if (statusMessage != null) {
        return statusMessage.toString();
      }
    }
  } on FormatException {
    return null;
  }
  return null;
}
