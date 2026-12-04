# FTP media links

AniSere can now pass a **direct `ftp://` media URL** to the bundled `media_kit` / libmpv player.
This is intended for a file URL supplied by a server owner or an account you are authorized to use.

Example custom source (`assets/custom_sources.json`):

```json
{
  "sources": [
    {
      "id": "my-ftp-library",
      "name": "My FTP Library",
      "urls": [
        "ftp://media.example.net/Movies/{titleSlug}.mkv"
      ],
      "types": ["movie"]
    }
  ]
}
```

The app does not issue HTTP `HEAD` requests for FTP addresses. A configured FTP URL is offered
to the player, which determines whether the server and file are reachable.

## Important limitations

- This is direct-file playback, **not FTP directory browsing, recursive search, or FTP server
  discovery**.
- Classic FTP is not encrypted. If credentials are required, a URL may contain user information
  (`ftp://username:password@host/path/file.mkv`), but those credentials can be exposed to the
  network. Use anonymous FTP or a trusted private network; do not reuse an important password.
- FTP credentials are redacted in the player's diagnostic URL/log display, but the media backend
  still needs the original URL to authenticate.
- FTPS/SFTP are not enabled by this change. They are different protocols and must not be assumed
  to work as `ftp://`.
- For private media libraries, prefer HTTPS or an authenticated Jellyfin/Emby server.

