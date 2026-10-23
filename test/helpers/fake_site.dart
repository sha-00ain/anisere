import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Serves directory listings from [pages], keyed by `host` + decoded path, e.g.
/// `10.0.0.5/Movies/`. Unknown pages answer 404.
MockClient fakeSite(Map<String, String> pages, {void Function()? onRequest}) {
  return MockClient((http.Request request) async {
    onRequest?.call();
    final String key = '${request.url.host}${Uri.decodeComponent(request.url.path)}';
    final String? html = pages[key];
    if (html == null) {
      return http.Response('Not found', 404);
    }
    return http.Response(html, 200);
  });
}

/// An Apache-style "Index of" page with a parent link and the given [hrefs].
String directoryIndex(String path, List<String> hrefs) {
  final String links = hrefs.map((String href) => '<a href="$href">$href</a>').join('\n');
  return '<html><head><title>Index of $path</title></head><body>'
      '<h1>Index of $path</h1>\n<a href="../">../</a>\n$links\n</body></html>';
}
