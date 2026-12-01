import 'dart:async';

import 'package:flower_power/eval/model/m_manga.dart';
import 'package:flower_power/eval/model/m_pages.dart';
import 'package:flower_power/models/manga.dart';
import 'package:flower_power/models/source.dart';
import 'package:flower_power/models/video.dart';
import 'package:flower_power/services/isolate_service.dart';

/// Why an extension isn't working, from the user's point of view: each kind
/// has its own fix (see ExtensionIssueBanner).
enum ExtensionIssue {
  /// Works.
  none,

  /// Needs the user to configure it (server, library, login, addons, ...).
  needsSetup,

  /// The site's Cloudflare check blocked it; passing it once in the built-in
  /// browser stores the clearance cookie.
  cloudflare,

  /// The local extension server isn't running (Mihon extensions).
  serverDown,

  /// The site is down, unreachable, or answering with server errors.
  siteDown,

  /// The site didn't answer in time.
  timeout,

  /// The extension itself is broken (site changed, incompatible build).
  broken,

  /// Loaded fine but returned nothing.
  empty,
}

/// Sorts an extension error into an [ExtensionIssue]. Matches the messages
/// extensions and the extension server actually produce; anything
/// unrecognised counts as [ExtensionIssue.broken].
ExtensionIssue classifyExtensionError(Object error) {
  if (error is TimeoutException) return ExtensionIssue.timeout;
  final m = error.toString().toLowerCase();
  bool has(List<String> needles) => needles.any(m.contains);

  if (has(['cloudflare', 'cf_clearance', 'just a moment'])) {
    return ExtensionIssue.cloudflare;
  }
  // The extension server on 127.0.0.1 refusing connections means it's not
  // running; a refused connection elsewhere is the site being down.
  if (has(['connection refused']) && has(['127.0.0.1', 'localhost'])) {
    return ExtensionIssue.serverDown;
  }
  if (has([
    'extension settings',
    'select library',
    'manually added',
    'not logged in',
    'log in',
    'login',
    'api key',
    'apikey',
    'configure',
    'set up',
    'setup required',
    'credentials',
    'username',
    'password',
  ])) {
    return ExtensionIssue.needsSetup;
  }
  if (has(['timeout', 'timed out'])) return ExtensionIssue.timeout;
  if (has([
    'socketexception',
    'failed host lookup',
    'connection refused',
    'connection reset',
    'network is unreachable',
    'handshake',
    // The site's own HTTP errors. A bare "statusCode: 500" is the extension
    // server wrapping any exception, so it says nothing about the site.
    'http error 5',
    'http error 404',
    'http error 410',
  ])) {
    return ExtensionIssue.siteDown;
  }
  return ExtensionIssue.broken;
}

/// Whether [error] is a Mihon extension failing to load its bundled zstd
/// library, which the iPhone extension server can't provide (the extension's
/// "Lite" build, if any, works without it).
bool isMissingZstdError(Object error) {
  final m = error.toString();
  return m.contains('NoClassDefFoundError') && m.contains('Zstd');
}

/// One extension's check: each step's timing, counts and error.
class ExtensionCheckResult {
  ExtensionCheckResult(this.source);

  final Source source;
  ExtensionIssue issue = ExtensionIssue.none;

  /// The first error, as the extension reported it.
  String? error;

  /// Per step ('popular', 'search', 'detail', 'video'): milliseconds, item
  /// count, and error if it failed.
  final ms = <String, int>{};
  final counts = <String, int>{};
  final errors = <String, String>{};
  String? searchQuery;

  bool get works => issue == ExtensionIssue.none;

  /// Total time of the steps that ran.
  int get totalMs => ms.values.fold(0, (a, b) => a + b);
}

/// Runs [source] through popular -> search -> detail (-> first episode's
/// video links for anime), the same calls browsing makes, each step bounded
/// by [stepTimeout]. A failed or empty popular list, or a detail page that
/// fails to load, makes the extension count as not working; search and
/// video failures are recorded but don't (they can be query- or
/// episode-specific).
Future<ExtensionCheckResult> checkExtension(
  Source source, {
  required String proxyServer,
  Duration stepTimeout = const Duration(seconds: 45),
  bool includeVideo = true,
}) async {
  final r = ExtensionCheckResult(source);
  final svc = getIsolateService;

  Future<T> step<T>(String name, Future<T> Function() run) async {
    final sw = Stopwatch()..start();
    try {
      return await run().timeout(stepTimeout);
    } catch (e) {
      r.errors[name] = e is TimeoutException
          ? 'timeout after ${stepTimeout.inSeconds}s'
          : _short(e.toString());
      r.error ??= r.errors[name];
      rethrow;
    } finally {
      r.ms[name] = sw.elapsedMilliseconds;
    }
  }

  final MPages? popular;
  try {
    popular = await step(
      'popular',
      () => svc.get<MPages?>(
        page: 1,
        source: source,
        serviceType: 'getPopular',
        proxyServer: proxyServer,
      ),
    );
  } catch (e) {
    r.issue = classifyExtensionError(e);
    return r;
  }
  final list = popular?.list ?? const [];
  r.counts['popular'] = list.length;
  if (list.isEmpty) {
    r.issue = ExtensionIssue.empty;
    return r;
  }

  final first = list.first;
  final word = (first.name ?? '')
      .split(RegExp(r'\s+'))
      .firstWhere((w) => w.length >= 3, orElse: () => first.name ?? 'a');
  r.searchQuery = word;
  try {
    final found = await step(
      'search',
      () => svc.get<MPages?>(
        query: word,
        filterList: const [],
        page: 1,
        source: source,
        serviceType: 'search',
        proxyServer: proxyServer,
      ),
    );
    r.counts['search'] = found?.list.length ?? 0;
  } catch (_) {}

  try {
    final detail = await step(
      'detail',
      () => svc.get<MManga?>(
        url: first.link,
        source: source,
        serviceType: 'getDetail',
        proxyServer: proxyServer,
      ),
    );
    r.counts['detail'] = detail?.chapters?.length ?? 0;
    // Resolving stream links is where AES decryption and the extension
    // server's crypto support get exercised.
    final episodeUrl = detail?.chapters?.firstOrNull?.url;
    if (includeVideo &&
        source.itemType == ItemType.anime &&
        episodeUrl != null) {
      try {
        final videos = await step(
          'video',
          () => svc.get<List<Video>>(
            url: episodeUrl,
            source: source,
            serviceType: 'getVideoList',
            proxyServer: proxyServer,
          ),
        );
        r.counts['video'] = videos.length;
      } catch (_) {}
    }
  } catch (e) {
    // Browsing works but titles can't be opened (e.g. Cloudflare only on
    // detail pages): nothing can be read, so that's not "working".
    r.issue = classifyExtensionError(e);
  }
  return r;
}

String _short(String s) => s.length > 300 ? '${s.substring(0, 300)}…' : s;
