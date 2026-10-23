int? _parseIpv4(String text) {
  final List<String> parts = text.trim().split('.');
  if (parts.length != 4) {
    return null;
  }
  int value = 0;
  for (final String part in parts) {
    final int? octet = int.tryParse(part);
    if (octet == null || octet < 0 || octet > 255) {
      return null;
    }
    value = (value << 8) | octet;
  }
  return value;
}

String _formatIpv4(int value) {
  return '${(value >> 24) & 255}.${(value >> 16) & 255}.${(value >> 8) & 255}.${value & 255}';
}

/// Expands `10.0.0.0/24` (usable hosts only) or a single `10.0.0.5` into addresses.
/// Returns null when [input] is invalid or covers more than [maxHosts] addresses.
List<String>? expandIpv4Range(String input, {int maxHosts = 1024}) {
  final List<String> parts = input.trim().split('/');
  final int? base = _parseIpv4(parts[0]);
  if (base == null) {
    return null;
  }
  if (parts.length == 1) {
    return <String>[_formatIpv4(base)];
  }
  if (parts.length != 2) {
    return null;
  }
  final int? prefix = int.tryParse(parts[1]);
  if (prefix == null || prefix < 0 || prefix > 32) {
    return null;
  }
  final int hostBits = 32 - prefix;
  final int total = 1 << hostBits;
  if (total > maxHosts) {
    return null;
  }
  final int mask = (0xFFFFFFFF << hostBits) & 0xFFFFFFFF;
  final int network = base & mask;
  final int first = total > 2 ? 1 : 0;
  final int last = total > 2 ? total - 2 : total - 1;
  return <String>[for (int i = first; i <= last; i++) _formatIpv4(network + i)];
}

/// Splits user input (commas, spaces, new lines) into addresses to scan.
/// Tokens that are invalid, too large, or would exceed [maxTotal] addresses go to `invalid`.
({List<String> hosts, List<String> invalid}) parseScanTargets(String raw, {int maxTotal = 2048}) {
  final Set<String> hosts = <String>{};
  final List<String> invalid = <String>[];
  for (final String token in raw.split(RegExp(r'[\s,;]+'))) {
    if (token.isEmpty) {
      continue;
    }
    final List<String>? expanded = expandIpv4Range(token);
    if (expanded == null || hosts.length + expanded.length > maxTotal) {
      invalid.add(token);
      continue;
    }
    hosts.addAll(expanded);
  }
  return (hosts: hosts.toList(), invalid: invalid);
}

/// Reads a port list such as `80, 8080`. Returns [fallback] when nothing valid is given.
List<int> parsePorts(String raw, {List<int> fallback = const <int>[80]}) {
  final Set<int> ports = <int>{};
  for (final String token in raw.split(RegExp(r'[\s,;]+'))) {
    final int? port = int.tryParse(token);
    if (port != null && port > 0 && port < 65536) {
      ports.add(port);
    }
  }
  return ports.isEmpty ? fallback : ports.take(10).toList();
}
