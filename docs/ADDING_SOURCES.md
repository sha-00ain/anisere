# Adding a source (step by step, VS Code)

A "source" is a place the player can get a video from. The player shows one button per source
under the video ([BDIX] [custom source] [My NAS] ...). It tries them by priority, moves to the
next one when a source finds nothing, takes longer than its time limit, or cannot play, and you
can tap any button yourself to switch.

Add only sources you have the right to use: your own server or NAS, your own files, public domain
or Creative Commons material, or services that allow it. A source must give a **direct video
address** (an .mp4/.mkv/.webm file or an .m3u8 playlist). Web pages with an embedded player do not
work in this player.

## The files you will touch

| File | What it is |
| --- | --- |
| `assets/custom_sources.json` | Way A (no code): sources defined with address templates. |
| `lib/features/sources/domain/source_models.dart` | The `SourceProvider` interface (read it once, do not edit). |
| `lib/features/sources/data/<your_source>.dart` | Way B: your own source class (new file). |
| `lib/features/sources/application/source_providers.dart` | The registry. One line per source. |
| `lib/features/sources/data/template_source.dart` | A configurable URL-template source example. |
| `test/<your_source>_test.dart` | Optional test (new file). |

## Way A: no code, only `assets/custom_sources.json`

Use this when the video files are at addresses you can build from the title, for example on your
own server.

1. In VS Code press `Ctrl+P`, type `custom_sources.json`, press Enter.
2. Replace the content with something like this (the addresses are made up, use yours):

```json
{
  "sources": [
    {
      "id": "home-nas",
      "name": "Home NAS",
      "priority": 30,
      "timeoutSeconds": 6,
      "types": ["movie"],
      "headers": {},
      "urls": [
        "http://192.168.0.5/movies/{title} ({year}).mp4",
        "http://192.168.0.5/movies/{titleSlug}.mkv"
      ]
    }
  ]
}
```

Fields: `id` (unique, required), `urls` (required, one or more templates), `name` (button text),
`priority` (lower is tried first; BDIX is 10, custom sources use their configured priority),
`timeoutSeconds` (default 6), `types` (`movie`, `series`, `anime`; leave out for all),
`headers` (sent with every request, for example `{"Authorization": "Bearer ..."}`).

Add `"page": true` when the addresses are web pages that contain the video link (not the video
file itself). The page is downloaded, searched for video links, and the streams are played with
browser-like headers. Spaces typed inside a template are written as %20 automatically.

Placeholders: `{title}` (URL-encoded), `{titleSlug}` (lower case with dashes), `{year}`, `{type}`,
`{id}`, `{tmdbId}`, `{anilistId}`, `{malId}`. A template is skipped for a title that has no value
for one of its placeholders (for example `{year}` when the year is unknown).
The app asks the server if each address exists (HEAD request) and keeps the ones that answer.

3. Save, then go to "Publish" below.

## Way B: write a source in Dart

Use this when you need more than an address template, for example your server has a search API.

### Step 1: create the file
1. In the Explorer panel, right-click the folder `lib/features/sources/data` -> New File.
2. Name it `my_server_source.dart`.
3. Paste this and change the address, id, name and the JSON handling to match your server:

```dart
import 'package:anisere/core/network/http_helpers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:http/http.dart' as http;

/// Example: your own server answers GET /find?title=...&year=...
/// with {"files": [{"name": "Movie.mp4", "url": "http://192.168.0.5:8080/files/Movie.mp4"}]}.
class MyServerSource extends SourceProvider {
  const MyServerSource({required this.client});

  final http.Client client;

  @override
  String get id => 'my-server'; // unique

  @override
  String get name => 'My server'; // button text

  @override
  int get priority => 30; // lower = tried earlier

  @override
  Duration get timeout => const Duration(seconds: 6); // then the next source is used

  // Optional: return false for titles this source can never have.
  // @override
  // bool supports(MediaModel media) => media.type == MediaType.movie;

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    final Uri uri = Uri.parse('http://192.168.0.5:8080/find').replace(
      queryParameters: <String, String>{
        'title': media.title,
        if (media.year != null) 'year': '${media.year}',
      },
    );
    final Map<String, dynamic> json = await getJson(client, uri);
    final List<dynamic> files = json['files'] as List<dynamic>? ?? const <dynamic>[];
    return <SourceStream>[
      for (final dynamic file in files)
        if (file is Map<String, dynamic> && file['url'] is String)
          SourceStream(
            label: (file['name'] as String?) ?? media.title,
            url: file['url'] as String,
            // headers: <String, String>{'Authorization': 'Bearer ...'},
          ),
    ];
  }
}
```

Rules for `resolve`: return the streams you found; return an empty list or throw when there is
nothing (the player then shows "Nothing found" or your error text on that button and moves on).
When a title has several files (episodes), return one `SourceStream` per file. The player shows a
"Files (n)" button to choose.

### Step 2: register it
1. `Ctrl+P`, type `source_providers.dart`, Enter.
2. At the top, with the other imports, add:
   `import 'package:anisere/features/sources/data/my_server_source.dart';`
3. In the list inside `sourceProvidersProvider`, below the line `// <- add your own SourceProvider here`,
   add: `MyServerSource(client: client),`

The list now looks like this:

```dart
  return <SourceProvider>[
    BdixSourceProvider(route: (MediaModel media) => _routeBdix(ref, media)),
    MyServerSource(client: client),
    ...custom,
  ];
```

That is all. The new button appears in the player automatically, sorted by `priority`.

### Step 3 (optional): a test
Copy `test/template_source_test.dart` to `test/my_server_source_test.dart` and change it. It uses
`MockClient` (package `http/testing.dart`) so no real server is needed. CI runs all tests before
building.

## Publish (both ways)
Open the terminal in VS Code (`Ctrl+` then the backtick key) and run:

```
cd D:\Projects\anisere
git add -A
git commit -m "Add my source"
git push
```

Then open GitHub -> Actions. "Analyze and test" must turn green first, then the Android/Windows
builds run. Download the new APK/ZIP from the run, install, open a title -> Watch.

If you have the Dart/Flutter extension and the Flutter SDK installed, VS Code underlines mistakes
while you type. If not, the Actions log shows the same errors (copy the failing step).

## If a source does not work
- Open the address in a normal browser first. If the browser cannot play it, the app cannot.
- The button shows the reason: "Nothing found", "Timed out" (raise `timeout`), or "Playback failed".
- In the player, the (i) button shows the address and the player log. "Copy" puts it on the clipboard.
- A server that needs a Referer or a login: add `headers` (Way A) or `headers:` in `SourceStream` (Way B).
- Plain `http://` addresses are allowed in this app.
- Test the address alone with Details -> "Play a link" before building a source around it.


Direct `ftp://` media-file URLs are also accepted in non-page URL templates. They are handed directly to libmpv without an HTTP availability probe; FTP directory browsing/search is not implemented. See `FTP_STREAMS.md` for security limitations.
