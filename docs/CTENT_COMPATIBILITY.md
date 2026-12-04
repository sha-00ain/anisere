# Ctent APK source compatibility audit

This note records only what is directly visible in the supplied decompiled `Ctent.zip`; it is
not a claim that every server in that app is publicly accessible or that its private server
catalog can be reused.

## Server types declared by the APK

The decompiled `com.ctent.app.data.model.ServerType` enum declares:

| APK type | Display label | Enum flags (catalog / files / web-only) |
|---|---|---|
| `CYBERFTP` | CyberFTP | true / false / false |
| `CIRCLEFTP` | CircleFTP | true / false / false |
| `DIRECTORY` | File Server | false / true / false |
| `PORTAL` | FTP Portal | false / true / false |
| `EMBY` | Emby | false / false / true |
| `JELLYFIN` | Jellyfin | false / false / true |
| `MEDIA_SITE` | Media Site | false / false / true |
| `ANIME_WEB` | Anime Site | false / false / true |
| `WEBSITE` | Website | false / false / true |
| `UNKNOWN` | Unknown | false / false / true |
| `CLOUD` | Cloud | true / false / false |

The flags are the enum's own `catalog`, `files`, and `webOnly` values. They do not, by themselves,
describe a complete protocol or guarantee playback compatibility.

## API paths visible in decompiled code

The APK's `com.ctent.app.data.meta.f` contains these CyberFTP catalog request patterns:

- `/api/v2/search?q={URL-encoded query}`
- `/api/v2/{movies|series}/{URL-encoded title}`

The second path is selected using the catalog item's media type. The inspected decompiled source
does not establish a complete public JSON schema for all server variants or a reliable direct
playback contract for these catalog APIs. Other playback-related methods in the directory
provider are heavily obfuscated / partially decompiled. Therefore AniSere does **not** invent
`/stream/`, HLS manifest, token, or subtitle endpoints from those incomplete fragments.

## What AniSere supports in this project

- HTTP directory/file listings with recursive media search (BDIX crawler).
- HTTP portal pages where media links are present in readable HTML/GET pages.
- Jellyfin and Emby using their documented server APIs and credentials entered by the user.
- VidNest and Vixsrc embed pages already registered in the online provider engine.
- Direct HTTP(S) media links and, in this update, direct `ftp://` media links.
- User-defined URL-template providers in `assets/custom_sources.json`.

## What remains separate / needs an authorized API contract

- CyberFTP and CircleFTP catalog discovery: needs the server base URLs and the exact response
  schema / playback hand-off for the particular servers the user is authorized to access.
- Cloud server support: the enum label alone does not identify a provider protocol.
- FTP Portal / raw FTP directory crawling: direct FTP file playback is not the same as browsing
  and searching FTP directories.
- JavaScript-only, login-protected, signed-token, CAPTCHA, and DRM-backed websites: a static HTML
  crawler cannot reproduce their interactive sessions or bypass their access controls.

To complete a specific CyberFTP/CircleFTP adapter, provide the server's official API documentation
or a test account/server you are authorized to use, plus sample redacted search and playback
responses. No private APK code, embedded credentials, or access-control bypass is copied here.
