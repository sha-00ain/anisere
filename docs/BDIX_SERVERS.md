# BDIX server lists

## Two lists
- `assets/bdix_catalog.json`: a catalog of known ISP server addresses (395 ISPs, about 700
  addresses). It is NOT probed at start-up. BDIX tab -> "Find servers (known list)" checks every
  address once (only the first 8 KB of each page is read) and adds the ones that answer with a
  file listing. Replace this file with a newer list of the same format (`[{"name": "...",
  "links": ["http://..."]}]`) to update it.
- `assets/bdix_servers.json`: the active servers a fresh install starts with (empty by default).

You can also add servers by hand, scan an address range, or import a JSON list (BDIX tab menu).
Only the servers in the active list are checked in the background and searched.

## Which servers work
Servers that show plain HTTP directory listings ("Index of /...", as made by Apache, nginx or
lighttpd). The app reads those pages to find your title. FTP-only servers and servers that need
a login or a JavaScript page (Jellyfin, Emby, h5ai) are not supported yet.

## JSON format
```json
{
  "servers": [
    {
      "name": "Example server",
      "url": "http://10.0.0.5/",
      "paths": ["/Movies/", "/TV Series/"],
      "enabled": true
    }
  ]
}
```
- `url` is required. A missing `http://` is added. `name`, `paths` and `enabled` are optional.
- `paths` are the folders to search. Without them the server root is searched.
- 10.0.0.5 above is a made-up address.

## How a title is found
1. The app checks every enabled server in the background (connect time = latency).
2. For a title it searches the reachable servers, fastest first, folder by folder, and matches
   folder or file names against the title, its original/romaji names and the year.
3. If nothing is found, or no server is reachable, it opens the online stream picker instead.


## Deep folder structures
BDIX servers are usually deep: root -> category -> sub-folder -> movie folder -> files. The search
goes level by level (up to 5 levels), opens every sub-folder of a small folder (a category list),
and for a folder with many sub-folders opens only the "index buckets" that can hold the title:
a year (`1999`), a decade (`1990s`, `1990-1999`), or a letter (`T`, `A-C`, `0-9`). "The Matrix" is
tried under both T and M. When a movie or series folder matches, its files are collected up to 3
levels deep (Season 1, CD1, Extras/Disc1 ...). Listing pages are recognised when they are titled
"Index of", "Directory listing for" or "Listing of". Pages that need JavaScript to show files (for
example h5ai) are not supported.

## Speed
- **Listing cache:** every folder listing is kept for 10 minutes, so a second search costs no
  request. After the servers are checked at start-up, the folder listings of the reachable
  servers are downloaded in the background ("warm-up").
- **Search starts early:** when search results appear (top 2 per category) and when a title page
  opens, the app already looks for that title on the BDIX servers. Tapping Watch then uses the
  answer that is already there (kept 10 minutes, also shared if the search is still running).
- **Parallel:** up to 8 servers are searched at the same time, and the fast servers' answers are
  used after 5 seconds without waiting for slow ones.
- **Mirrors:** the same file name on two servers is a mirror. If playback fails, the player tries
  the same file on the next server before it leaves BDIX.
- **Headers:** BDIX streams are requested with a browser User-Agent and the server address as
  Referer.

## Pages that are not directory listings
"Play a link" accepts a web page too: the page is downloaded (first 1 MB) and searched for video
links (`<video>`, `<source>`, links to .mp4/.m3u8/.mkv/.avi/.flv/.webm/.mov/.m4v, and addresses
inside scripts), best format first, and played with browser-like headers. In
`assets/custom_sources.json` a source with `"page": true` does the same for its addresses (see
ADDING_SOURCES.md).

A background WebView that listens to the page's network requests (for pages that build the video
address with JavaScript) is not included: it needs a WebView plugin with its own native build.
`PageResolver` (`lib/features/sources/data/page_resolver.dart`) is the place where it would plug in.
