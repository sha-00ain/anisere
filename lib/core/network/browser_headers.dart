/// A common desktop browser User-Agent. Some servers refuse requests without one.
const String browserUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/124.0.0.0 Safari/537.36';

/// Headers a browser would send when opening [url]: a User-Agent and the server's own
/// address as Referer (`http://host:port/`).
Map<String, String> browserHeadersFor(Uri url) {
  return <String, String>{
    'User-Agent': browserUserAgent,
    'Referer': '${url.scheme}://${url.authority}/',
  };
}
