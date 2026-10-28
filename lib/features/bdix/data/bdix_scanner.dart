import 'package:anisere/core/network/http_helpers.dart';
import 'package:anisere/core/utils/task_pool.dart';
import 'package:anisere/features/bdix/data/bdix_catalog.dart';
import 'package:anisere/features/bdix/data/bdix_prober.dart';
import 'package:anisere/features/bdix/data/directory_listing.dart';
import 'package:anisere/features/bdix/data/server_inspector.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:http/http.dart' as http;

class ScanCancelToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;
}

class _Probe {
  const _Probe(this.uri, this.name);

  final Uri uri;
  final String name;
}

/// Looks for media servers. An address counts as found when it accepts a connection and is
/// either a directory listing ("Index of /") or a Jellyfin/Emby server. Only the first few KB
/// of each page are read.
class BdixScanner {
  BdixScanner({
    required this.client,
    TcpConnect? connect,
    this.connectTimeout = const Duration(milliseconds: 1500),
    this.httpTimeout = const Duration(seconds: 3),
    this.concurrency = 48,
  }) : connect = connect ?? defaultTcpConnect;

  final http.Client client;
  final TcpConnect connect;
  final Duration connectTimeout;
  final Duration httpTimeout;
  final int concurrency;

  /// Scans every [hosts] x [ports] combination.
  Future<List<BdixServer>> scan({
    required List<String> hosts,
    required List<int> ports,
    ScanCancelToken? cancel,
    void Function(int done, int total, int found)? onProgress,
    void Function(BdixServer server)? onFound,
  }) {
    final List<_Probe> probes = <_Probe>[
      for (final String host in hosts)
        for (final int port in ports)
          _Probe(
            Uri(scheme: 'http', host: host, port: port == 80 ? null : port, path: '/'),
            port == 80 ? host : '$host:$port',
          ),
    ];
    return _run(probes, cancel, onProgress, onFound);
  }

  /// Scans the addresses of the built-in server list.
  Future<List<BdixServer>> scanCandidates({
    required List<CatalogCandidate> candidates,
    ScanCancelToken? cancel,
    void Function(int done, int total, int found)? onProgress,
    void Function(BdixServer server)? onFound,
  }) {
    final List<_Probe> probes = <_Probe>[
      for (final CatalogCandidate candidate in candidates)
        _Probe(candidate.uri, candidate.name),
    ];
    return _run(probes, cancel, onProgress, onFound);
  }

  Future<List<BdixServer>> _run(
    List<_Probe> probes,
    ScanCancelToken? cancel,
    void Function(int done, int total, int found)? onProgress,
    void Function(BdixServer server)? onFound,
  ) async {
    int found = 0;
    final List<BdixServer?> results = await runPooled<_Probe, BdixServer?>(
      probes,
      concurrency,
      (_Probe probe) async {
        final BdixServer? server = await _check(probe);
        if (server != null) {
          found++;
          onFound?.call(server);
        }
        return server;
      },
      isCancelled: () => cancel?.isCancelled ?? false,
      onProgress: (int done, int total) => onProgress?.call(done, total, found),
    );
    return <BdixServer>[
      for (final BdixServer? server in results)
        if (server != null) server,
    ];
  }

  Future<BdixServer?> _check(_Probe probe) async {
    final Uri uri = probe.uri;
    final int port = uri.hasPort ? uri.port : (uri.scheme == 'https' ? 443 : 80);
    final Duration? latency = await connect(uri.host, port, connectTimeout);
    if (latency == null) {
      return null;
    }
    try {
      final String? body = await fetchTextPrefix(client, uri).timeout(httpTimeout);
      if (body != null && looksLikeDirectoryListing(body)) {
        return BdixServer(name: probe.name, baseUrl: uri.toString(), origin: BdixOrigin.scan);
      }
      // Not a file listing: it may be a Jellyfin or Emby server (modern site with search).
      final MediaServerInfo? info = await detectMediaServer(client, uri);
      if (info == null) {
        return null;
      }
      return BdixServer(
        name: '${probe.name} (${info.product})',
        baseUrl: uri.toString(),
        origin: BdixOrigin.scan,
        kind: BdixKind.mediaServer,
      );
    } catch (_) {
      return null;
    }
  }
}
