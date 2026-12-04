import 'dart:convert';

enum BdixOrigin { seed, user, scan, imported }

/// What kind of server it is.
/// - [listing]: generic HTTP file indexes and static/custom website portals. The app crawls
///   nested folders, same-site pages, GET search forms and embedded media URLs.
/// - [mediaServer]: a Jellyfin or Emby server. The app uses its API for search and playback.
enum BdixKind { listing, mediaServer }

/// Returns a canonical `scheme://host[:port]/path/` string, or null when [input] is not a
/// usable http(s) address. A missing scheme means http.
String? normalizeBaseUrl(String input) {
  String text = input.trim();
  if (text.isEmpty) {
    return null;
  }
  if (!text.contains('://')) {
    text = 'http://$text';
  }
  final Uri? uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return null;
  }
  String path = uri.path.isEmpty ? '/' : uri.path;
  if (!path.endsWith('/')) {
    path = '$path/';
  }
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: path,
  ).toString();
}

/// Cleans media folder paths: each starts and ends with `/`; empty input means the root.
List<String> normalizePaths(List<String> paths) {
  final List<String> result = <String>[];
  for (final String raw in paths) {
    String path = raw.trim();
    if (path.isEmpty) {
      continue;
    }
    if (!path.startsWith('/')) {
      path = '/$path';
    }
    if (!path.endsWith('/')) {
      path = '$path/';
    }
    if (!result.contains(path)) {
      result.add(path);
    }
  }
  return result.isEmpty ? <String>['/'] : result;
}

/// A BDIX media server that exposes standard HTTP directory listings.
class BdixServer {
  const BdixServer({
    required this.name,
    required this.baseUrl,
    this.paths = const <String>['/'],
    this.enabled = true,
    this.origin = BdixOrigin.user,
    this.kind = BdixKind.listing,
    this.username,
    this.password,
  });

  /// Returns null when [url] is not a usable http(s) address.
  static BdixServer? tryCreate({
    required String name,
    required String url,
    List<String> paths = const <String>['/'],
    bool enabled = true,
    BdixOrigin origin = BdixOrigin.user,
    BdixKind kind = BdixKind.listing,
    String? username,
    String? password,
  }) {
    final String? normalized = normalizeBaseUrl(url);
    if (normalized == null) {
      return null;
    }
    final String cleanName = name.trim().isEmpty ? Uri.parse(normalized).host : name.trim();
    return BdixServer(
      name: cleanName,
      baseUrl: normalized,
      paths: normalizePaths(paths),
      enabled: enabled,
      origin: origin,
      kind: kind,
      username: (username == null || username.trim().isEmpty) ? null : username.trim(),
      password: (password == null || password.isEmpty) ? null : password,
    );
  }

  /// Parses one entry of a server list. Returns null when the entry is unusable.
  static BdixServer? fromJson(
    Object? json, {
    BdixOrigin fallbackOrigin = BdixOrigin.imported,
  }) {
    if (json is! Map<String, dynamic>) {
      return null;
    }
    final Object? url = json['url'];
    if (url is! String) {
      return null;
    }
    final Object? name = json['name'];
    final Object? rawPaths = json['paths'];
    final List<String> paths = rawPaths is List<dynamic>
        ? <String>[
            for (final Object? path in rawPaths)
              if (path is String) path,
          ]
        : const <String>[];
    final Object? enabled = json['enabled'];
    final Object? originName = json['origin'];
    BdixOrigin origin = fallbackOrigin;
    if (originName is String) {
      for (final BdixOrigin candidate in BdixOrigin.values) {
        if (candidate.name == originName) {
          origin = candidate;
        }
      }
    }
    BdixKind kind = BdixKind.listing;
    final Object? kindName = json['kind'];
    if (kindName is String) {
      for (final BdixKind candidate in BdixKind.values) {
        if (candidate.name == kindName) {
          kind = candidate;
        }
      }
    }
    final Object? username = json['username'];
    final Object? password = json['password'];
    return tryCreate(
      name: name is String ? name : '',
      url: url,
      paths: paths,
      enabled: enabled is bool ? enabled : true,
      origin: origin,
      kind: kind,
      username: username is String ? username : null,
      password: password is String ? password : null,
    );
  }

  final String name;

  /// Canonical base address, always ends with `/`. Also the unique id.
  final String baseUrl;

  /// Folders searched for media, relative to [baseUrl].
  final List<String> paths;
  final bool enabled;
  final BdixOrigin origin;
  final BdixKind kind;

  /// Login for a [BdixKind.mediaServer]. Empty means the app tries a guest user.
  final String? username;
  final String? password;

  String get id => baseUrl;
  Uri get baseUri => Uri.parse(baseUrl);
  String get host => baseUri.host;
  int get port {
    final Uri uri = baseUri;
    if (uri.hasPort) {
      return uri.port;
    }
    return uri.scheme == 'https' ? 443 : 80;
  }

  BdixServer copyWith({
    String? name,
    bool? enabled,
    List<String>? paths,
    BdixKind? kind,
    String? username,
    String? password,
  }) {
    return BdixServer(
      name: name ?? this.name,
      baseUrl: baseUrl,
      paths: paths ?? this.paths,
      enabled: enabled ?? this.enabled,
      origin: origin,
      kind: kind ?? this.kind,
      username: username ?? this.username,
      password: password ?? this.password,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'url': baseUrl,
        'paths': paths,
        'enabled': enabled,
        'origin': origin.name,
        'kind': kind.name,
        if (username != null) 'username': username,
        if (password != null) 'password': password,
      };
}

/// Reads a server list. Accepts `{"servers": [...]}` or a bare array. Bad entries are skipped.
List<BdixServer> parseServerList(Object? json, {BdixOrigin origin = BdixOrigin.imported}) {
  Object? entries = json;
  if (json is Map<String, dynamic>) {
    entries = json['servers'];
  }
  if (entries is! List<dynamic>) {
    return const <BdixServer>[];
  }
  return <BdixServer>[
    for (final Object? entry in entries)
      if (BdixServer.fromJson(entry, fallbackOrigin: origin) case final BdixServer server) server,
  ];
}

String encodeServers(List<BdixServer> servers) {
  return jsonEncode(<String, dynamic>{
    'servers': <Map<String, dynamic>>[for (final BdixServer server in servers) server.toJson()],
  });
}

List<BdixServer> decodeServers(String raw) {
  try {
    return parseServerList(jsonDecode(raw), origin: BdixOrigin.user);
  } on FormatException {
    return const <BdixServer>[];
  }
}
