# Flower Power extensions

Lightweight JavaScript extensions that run inside the app, with no extension
server, so they work on iPhone and load quickly on every platform.

| Extension | Site |
|---|---|
| Asura Scans (Lite) | asurascans.com (public JSON API) |
| Flame Comics (Lite) | flamecomics.xyz (site data files) |

Add this repository in the app under Settings → Browse → Manga extension
repositories with the URL of `index.json` in this folder.

When changing an extension, bump `version` in both the script's
`mangayomiSources` header and `index.json`, so installed copies update.
