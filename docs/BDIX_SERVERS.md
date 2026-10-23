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
