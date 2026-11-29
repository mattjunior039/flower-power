# Changelog

The newest section is used as the GitHub release notes, which the app's
update dialog shows. Keep it written for people using the app.

## Next release

### Faster
- Browsing, searching and opening titles is noticeably faster, especially for Mihon extensions. The app now reuses connections and loaded extensions instead of starting from scratch every time.
- Global search checks more extensions at once and no longer waits forever on one that doesn't answer.
- Pages load faster on weak mobile data or Wi-Fi: the page you're looking at downloads first, the reader adapts how many pages it fetches at once to your connection, and stalled downloads are retried instead of hanging.
- **New: Download ahead while reading** (Settings → Downloads). Downloads the next 1–3 chapters in the background so they open instantly, even if your signal drops. Respects "Only on Wi-Fi".

### Extensions
- **New: Check extensions** (Settings → Browse). Tests every installed extension and lists the ones that need attention, each with the reason and a one-tap fix.
- When an extension fails, the app now says why and offers the fix: open the site to pass a Cloudflare check, open the extension's settings, or start the extension server. It retries when you come back.
- Extension updates work again for repositories that use the newer index format (for example yuzono and salmanbappi).
- Desktop: the extension server is now the official v1.1.1. Many more extensions work, including Asura Scans, MangaFire, Torrentio and MangaDex. If your installed server is older, a banner offers the update.

### iPhone
- The built-in extension server is updated, so many more extensions work. Opening titles in extensions like HentaiHaven no longer fails with an error.
- Searching many extensions at once no longer overwhelms the extension server. The first extension request after opening the app can take a little longer while the server starts.

### Fixes
- Video player: the bundled mpv configuration, shaders and custom buttons install correctly again.
- Scheduled backups now also run while the app stays open, not only at launch.
- "Update all" for extensions keeps going if you leave the screen.
- Cover images with links starting with `//` load again.
- Library covers from some extensions no longer go blank after restarting the app.
- Quitting the app on desktop also stops the extension server.
- The torrent server works on macOS 12 and later.

### Important: Android
- **Flower Power now installs as its own app** (`com.mattjunior039.flowerpower`), separate from Mangayomi. If you used an earlier Android build, it will appear as a second app. To move your library: in the old app, go to More → Data and storage → Create backup, then use Restore backup on the same screen in the new app.

### Desktop
- macOS and Linux now use Flower Power's own app ID. Your library and settings move over automatically the first time you open this version.
