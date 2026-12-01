import 'dart:async';

import 'package:isar_community/isar.dart';
import 'package:flower_power/eval/model/m_manga.dart';
import 'package:flower_power/main.dart' show isar;
import 'package:flower_power/models/manga.dart';
import 'package:flower_power/repositories/manga_repository.dart';
import 'package:flower_power/repositories/settings_repository.dart';
import 'package:flower_power/services/isolate_service.dart';
import 'package:flower_power/utils/utils.dart';

/// Covers from Mihon extensions often come back as links to the extension
/// server's image proxy: `http://127.0.0.1:<port>/image/<token>`. Those are
/// saved with the library, but the server picks a new port on every start
/// and only knows the tokens it handed out since then, so after a restart
/// the saved links point at nothing and library covers go blank.

bool isExtensionServerImageUrl(String url) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
      uri.path.startsWith('/image/');
}

/// [url] without the port, so the image cache keeps finding a proxy image
/// across restarts (the server's tokens are stable, its port is not).
String normalizeImageCacheUrl(String url) {
  if (!isExtensionServerImageUrl(url)) return url;
  final uri = Uri.parse(url);
  return 'http://127.0.0.1${uri.path}${uri.hasQuery ? '?${uri.query}' : ''}';
}

/// [url] pointed at the extension server's current address.
String withCurrentServerPort(String url) {
  if (!isExtensionServerImageUrl(url)) return url;
  final current = Uri.tryParse(
    settingsRepository.currentOrNull?.androidProxyServer ?? '',
  );
  if (current == null || !current.hasPort) return url;
  return Uri.parse(url).replace(port: current.port).toString();
}

/// One attempt per cover per run: the result (fresh link or null) is kept,
/// so a cover the extension can't fix doesn't re-trigger a details fetch on
/// every rebuild of its tile.
final _attempts = <String, Future<String?>>{};

/// Gets a working cover for library entries whose saved cover is a stale
/// proxy link: re-fetches the title's details from its extension (which
/// registers the cover with the running server), saves the fresh link and
/// returns it. Null if there's no such entry or the extension can't help.
///
/// Only a fallback: pointing the saved link at the server's current port
/// ([withCurrentServerPort]) is what usually makes the cover load. Bounded
/// so an image never waits on it for long.
Future<String?> refreshStaleProxyImage(String storedUrl) =>
    _attempts[storedUrl] ??= _refresh(
      storedUrl,
    ).timeout(const Duration(seconds: 20), onTimeout: () => null);

Future<String?> _refresh(String storedUrl) async {
  try {
    final mangas = await isar.mangas
        .filter()
        .imageUrlEqualTo(storedUrl)
        .findAll();
    if (mangas.isEmpty) return null;
    final manga = mangas.first;
    final source = getSource(
      manga.lang ?? '',
      manga.source ?? '',
      manga.sourceId,
      installedOnly: true,
    );
    if (source == null || manga.link == null) return null;
    final detail = await getIsolateService
        .get<MManga?>(
          url: manga.link,
          source: source,
          serviceType: 'getDetail',
          proxyServer: settingsRepository.currentOrNull?.androidProxyServer,
        )
        .timeout(const Duration(seconds: 20));
    final fresh = detail?.imageUrl;
    if (fresh == null || fresh.isEmpty || fresh == storedUrl) return null;
    await mangaRepository.putAll([
      for (final m in mangas) m..imageUrl = fresh,
    ]);
    return fresh;
  } catch (_) {
    return null;
  }
}
