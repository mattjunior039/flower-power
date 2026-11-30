import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http show ClientException, get;
import 'package:http_interceptor/http_interceptor.dart';
import 'package:flower_power/eval/http_response_extensions.dart';
import 'package:flower_power/eval/model/filter.dart';
import 'package:flower_power/eval/model/m_chapter.dart';
import 'package:flower_power/eval/model/m_manga.dart';
import 'package:flower_power/eval/model/m_pages.dart';
import 'package:flower_power/eval/model/source_preference.dart';
import 'package:flower_power/models/page.dart';
import 'package:flower_power/models/source.dart';
import 'package:flower_power/models/video.dart';
import 'package:flower_power/repositories/settings_repository.dart';
import 'package:flower_power/services/http/m_client.dart';
import 'package:flower_power/services/m_extension_server.dart';

import '../../models/manga.dart';
import '../interface.dart';
import 'models.dart';

class MihonExtensionService implements ExtensionService {
  late String androidProxyServer;
  @override
  late Source source;
  late final InterceptedClient client = MClient.init();

  MihonExtensionService(this.source, this.androidProxyServer);

  @override
  void dispose() {}

  @override
  Map<String, String> getHeaders() {
    return source.headers != null && source.headers!.isNotEmpty
        ? (jsonDecode(source.headers!) as Map?)?.toMapStringString ?? {}
        : {};
  }

  @override
  bool get supportsLatest {
    return source.supportLatest ?? false;
  }

  @override
  String get sourceBaseUrl {
    return source.baseUrl!;
  }

  @override
  Future<MPages> getPopular(int page) async {
    final name = source.itemType == ItemType.anime ? "Anime" : "Manga";
    final res = await _dalvik({
      "method": "getPopular$name",
      // The app counts pages from 1, like the extensions; "+ 1" skipped
      // every source's real first page (and broke ones that build their
      // list on page 1).
      "page": max(1, page),
      "search": "",
      "preferences": getSourcePreferences(),
      "lang": source.lang,
      "sourceId": source.id?.toString(),
    });
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final pages = MangaPages.fromJson(data, source.itemType);
    return MPages(
      list: pages.list
          .map(
            (e) => MManga(
              name: e.title,
              link: e.url,
              artist: e.artist,
              author: e.author,
              description: e.description,
              genre: e.genre,
              status: e.status,
              imageUrl: e.thumbnailUrl,
              chapters: [],
            ),
          )
          .toList(),
      hasNextPage: pages.hasNextPage,
    );
  }

  @override
  Future<MPages> getLatestUpdates(int page) async {
    final name = source.itemType == ItemType.anime ? "Anime" : "Manga";
    final res = await _dalvik({
      "method": "getLatest$name",
      // The app counts pages from 1, like the extensions; "+ 1" skipped
      // every source's real first page (and broke ones that build their
      // list on page 1).
      "page": max(1, page),
      "search": "",
      "preferences": getSourcePreferences(),
      "lang": source.lang,
      "sourceId": source.id?.toString(),
    });
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final pages = MangaPages.fromJson(data, source.itemType);
    return MPages(
      list: pages.list
          .map(
            (e) => MManga(
              name: e.title,
              link: e.url,
              artist: e.artist,
              author: e.author,
              description: e.description,
              genre: e.genre,
              status: e.status,
              imageUrl: e.thumbnailUrl,
              chapters: [],
            ),
          )
          .toList(),
      hasNextPage: pages.hasNextPage,
    );
  }

  @override
  Future<MPages> search(String query, int page, List<dynamic> filters) async {
    final name = source.itemType == ItemType.anime ? "Anime" : "Manga";
    final res = await _dalvik({
      "method": "getSearch$name",
      "page": max(1, page),
      "search": query,
      "filterList": _convertFilters(filters),
      "preferences": getSourcePreferences(),
      "lang": source.lang,
      "sourceId": source.id?.toString(),
    });
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final pages = MangaPages.fromJson(data, source.itemType);
    return MPages(
      list: pages.list
          .map(
            (e) => MManga(
              name: e.title,
              link: e.url,
              artist: e.artist,
              author: e.author,
              description: e.description,
              genre: e.genre,
              status: e.status,
              imageUrl: e.thumbnailUrl,
              chapters: [],
            ),
          )
          .toList(),
      hasNextPage: pages.hasNextPage,
    );
  }

  @override
  Future<MManga> getDetail(String url) async {
    final name = source.itemType == ItemType.anime ? "Anime" : "Manga";
    final res = await _dalvik({
      "method": "getDetails$name",
      if (source.itemType == ItemType.manga) "mangaData": {"url": url},
      if (source.itemType == ItemType.anime) "animeData": {"url": url},
      "preferences": getSourcePreferences(),
      "lang": source.lang,
      "sourceId": source.id?.toString(),
    });
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final chapters = await getChapterList(url);
    return MManga(
      name: data['title'],
      link: data['url'],
      artist: data['artist'],
      author: data['author'],
      description: data['description'],
      genre:
          (data['genre'] as String?)
              ?.split(',')
              .map((e) => e.toString())
              .toList() ??
          [],
      status: switch (data['status'] as int?) {
        1 => Status.ongoing,
        2 => Status.completed,
        4 => Status.publishingFinished,
        5 => Status.canceled,
        6 => Status.onHiatus,
        _ => Status.unknown,
      },
      imageUrl: data['thumbnail_url'],
      chapters: chapters,
    );
  }

  Future<List<MChapter>> getChapterList(String url) async {
    final res = await _dalvik({
      "method": source.itemType == ItemType.anime
          ? "getEpisodeList"
          : "getChapterList",
      if (source.itemType == ItemType.manga) "mangaData": {"url": url},
      if (source.itemType == ItemType.anime) "animeData": {"url": url},
      "preferences": getSourcePreferences(),
      "lang": source.lang,
      "sourceId": source.id?.toString(),
    });
    final data = jsonDecode(res.body) as List;
    return data
        .map(
          (e) => MChapter(
            name: e['name'],
            url: e['url'],
            dateUpload:
                (e['date_upload'] as int?)?.toString() ??
                DateTime.now().millisecondsSinceEpoch.toString(),
            scanlator: e['scanlator'],
          ),
        )
        .toList();
  }

  @override
  Future<List<PageUrl>> getPageList(String url) async {
    final res = await _dalvik({
      "method": "getPageList",
      "chapterData": {"url": url},
      "preferences": getSourcePreferences(),
      "lang": source.lang,
      "sourceId": source.id?.toString(),
    });
    final data = jsonDecode(res.body) as List;
    return data.map((e) => PageUrl(e['imageUrl'])).toList();
  }

  @override
  Future<List<Video>> getVideoList(String url) async {
    final res = await _dalvik({
      "method": "getVideoList",
      "episodeData": {"url": url},
      "preferences": getSourcePreferences(),
      "lang": source.lang,
      "sourceId": source.id?.toString(),
    });
    final data = jsonDecode(res.body) as List;
    return data.map((e) {
      final tempHeaders =
          e['headers']?['namesAndValues\$okhttp'] as List<dynamic>?;
      final Map<String, String> headers = {};
      if (tempHeaders != null) {
        for (var i = 0; i + 1 < tempHeaders.length; i += 2) {
          headers[tempHeaders[i]] = tempHeaders[i + 1];
        }
      }
      return Video(
        e['videoUrl'],
        e['quality'],
        e['url'],
        headers: headers,
        audios:
            (e['audioTracks'] as List?)
                ?.map(
                  (e) => Track(
                    file: e['file'] ?? e['url'],
                    label: e['label'] ?? e['lang'],
                  ),
                )
                .toList() ??
            [],
        subtitles:
            (e['subtitleTracks'] as List?)
                ?.map(
                  (e) => Track(
                    file: e['file'] ?? e['url'],
                    label: e['label'] ?? e['lang'],
                  ),
                )
                .toList() ??
            [],
      );
    }).toList();
  }

  @override
  Future<String> getHtmlContent(String name, String url) async {
    return "";
  }

  @override
  Future<String> cleanHtmlContent(String html) async {
    return html;
  }

  @override
  FilterList getFilterList() {
    return source.getFilterList() ?? FilterList([]);
  }

  @override
  List<SourcePreference> getSourcePreferences() {
    if (source.preferenceList == null) {
      return [];
    }
    final data = jsonDecode(source.preferenceList!) as List;
    return data.map((e) => SourcePreference.fromJson(e)).toList();
  }

  List<dynamic> _convertFilters(List<dynamic> filters) {
    return filters.expand((e) sync* {
      if (e is TextFilter) {
        yield {"name": e.name, "stateString": e.state, "type": "TextFilter"};
      } else if (e is GroupFilter) {
        yield {
          "name": e.name,
          "stateList": e.state.expand((e) sync* {
            if (e is CheckBoxFilter) {
              yield {
                "name": e.name,
                "stateBoolean": e.state,
                "type": "CheckBoxFilter",
              };
            } else if (e is TriStateFilter) {
              yield {
                "name": e.name,
                "stateInt": e.state,
                "type": "TriStateFilter",
              };
            }
          }).toList(),
          "type": "GroupFilter",
        };
      } else if (e is SelectFilter) {
        yield {"name": e.name, "stateInt": e.state, "type": "SelectFilter"};
      } else if (e is SortFilter) {
        yield {
          "name": e.name,
          "stateSort": {"ascending": e.state.ascending, "index": e.state.index},
          "type": "SortFilter",
        };
      }
    }).toList();
  }

  /// Server-issued handles (`X-Mangayomi-Extension-Id`) for extensions the
  /// server already has loaded. With one, a call sends the handle instead of
  /// the whole base64 APK (hundreds of KB to MBs, re-encoded and uploaded on
  /// every request). Keyed by server address too: a restarted server forgets
  /// its handles and answers 409, and the next call resends the APK.
  static final _extensionHandles = <String, String>{};

  late final String _handleKey =
      '${source.id}|${source.version}|${source.sourceCode?.hashCode}';

  static const _dalvikTimeout = Duration(seconds: 120);

  /// How long a call waits for a starting/resuming server before giving up.
  static const _serverWaitLimit = Duration(seconds: 60);

  static Future<bool> _serverAnswers(String server) async {
    try {
      final res = await http
          .get(Uri.parse('$server/'))
          .timeout(const Duration(seconds: 2));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<Response> _dalvik(Map<String, dynamic> body) async {
    final request = <String, dynamic>{
      ...body,
      // Picks the right source inside multi-source extensions; the sourceId
      // we send is a Dart hash the server can't map back.
      'sourceBaseUrl': ?source.baseUrl,
    };
    var server = androidProxyServer;
    Future<Response> post(Map<String, dynamic> b) async {
      Future<Response> retryOnRecoveredServer() async {
        // The server is still starting, resuming after the app was in the
        // background (the iOS server pauses there and takes a while to come
        // back), or restarted on a new port. Wait until it answers, then
        // retry once at its current address. (Restarting it from here was
        // tried and killed a server that was still booting on iOS.)
        await MExtensionServerPlatform.waitForStartup();
        final deadline = DateTime.now().add(_serverWaitLimit);
        while (true) {
          final current = settingsRepository.currentOrNull?.androidProxyServer;
          if (current != null && current.isNotEmpty) server = current;
          if (await _serverAnswers(server) ||
              DateTime.now().isAfter(deadline)) {
            break;
          }
          await Future.delayed(const Duration(seconds: 1));
        }
        return _post(server, b);
      }

      try {
        return await _post(server, b);
      } on SocketException {
        return retryOnRecoveredServer();
      } on http.ClientException catch (e) {
        // "Connection closed before full header was received": the server
        // went away mid-request.
        if (!e.message.toLowerCase().contains('connection')) rethrow;
        return retryOnRecoveredServer();
      }
    }

    final handle = _extensionHandles['$server|$_handleKey'];
    if (handle != null) {
      final res = await post({...request, 'extensionId': handle});
      if (!_isHandleGone(res)) {
        hasError(res);
        return res;
      }
      _extensionHandles.remove('$server|$_handleKey');
    }
    final res = await post({...request, 'data': source.sourceCode});
    final issued = res.headers['x-mangayomi-extension-id'];
    if (res.statusCode == 200 && issued != null && issued.isNotEmpty) {
      _extensionHandles['$server|$_handleKey'] = issued;
    }
    hasError(res);
    return res;
  }

  Future<Response> _post(String server, Map<String, dynamic> body) async {
    // The iOS server is an interpreter-only JVM inside the app: loading an
    // extension (dex conversion) is heavy, and several at once overwhelmed
    // it until it stopped answering. Loads go one at a time there and other
    // calls two at a time; elsewhere the server copes with the load.
    final isLoad = body.containsKey('data');
    final gates = Platform.isIOS
        ? [_iosCallGate, if (isLoad) _iosLoadGate]
        : const <_Gate>[];
    for (final g in gates) {
      await g.acquire();
    }
    try {
      return await client
          .post(
            Uri.parse('$server/dalvik'),
            body: jsonEncode(body),
            headers: getCookie(),
          )
          .timeout(_dalvikTimeout);
    } finally {
      for (final g in gates.reversed) {
        g.release();
      }
    }
  }

  static final _iosCallGate = _Gate(2);
  static final _iosLoadGate = _Gate(1);

  static bool _isHandleGone(Response res) {
    if (res.statusCode == 409) return true;
    try {
      final decoded = jsonDecode(res.body);
      return decoded is Map && decoded['code'] == 409;
    } catch (_) {
      return false;
    }
  }

  /// Headers forwarded to the extension server with every call. The server
  /// (v1.1+) applies the forwarded user agent to the extension's own requests,
  /// replacing the extension's UA — and with none forwarded it falls back to a
  /// browser UA of its own. Some APIs reject browser UAs (MangaDex answers 403,
  /// surfacing as "Failed to bypass Cloudflare"), so:
  /// - with site cookies, send the app UA: a Cloudflare clearance cookie is
  ///   bound to the UA of the webview that earned it;
  /// - otherwise send the UA the extension itself declares, if any;
  /// - otherwise the app UA, as before.
  Map<String, String> getCookie() {
    final cookies = MClient.getCookiesPref(source.baseUrl!);
    final appUserAgent = settingsRepository.current.userAgent;
    final userAgent = cookies.isEmpty
        ? (_declaredUserAgent ?? appUserAgent)
        : appUserAgent;
    return {...cookies, 'user-agent': ?userAgent};
  }

  late final String? _declaredUserAgent = () {
    final raw = source.headers;
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map;
      for (final e in map.entries) {
        if (e.key.toString().toLowerCase() == 'user-agent' &&
            e.value is String &&
            (e.value as String).isNotEmpty) {
          return e.value as String;
        }
      }
    } catch (_) {}
    return null;
  }();
}

void hasError(Response response) {
  Map<String, dynamic>? decoded;
  try {
    final parsed = jsonDecode(response.body);
    if (parsed is Map<String, dynamic>) decoded = parsed;
  } catch (_) {
    // Not valid JSON - the Android extension bridge (the device/emulator
    // configured in Settings > Browse > Extension Server) returned something
    // other than the expected response, most likely because it crashed, was
    // unreachable, or dropped the connection mid-response. Say so clearly
    // instead of letting the caller's own jsonDecode() on the same empty/
    // malformed body fail moments later with a bare "Unexpected end of
    // input" that gives no indication of the actual cause.
    if (response.body.trim().isEmpty) {
      throw "The Android extension bridge server returned an empty response "
          "(HTTP ${response.statusCode}). Check that the device/emulator set "
          "in Settings > Browse > Extension Server is running and reachable.";
    }
    throw "The Android extension bridge server returned an unexpected "
        "response (HTTP ${response.statusCode}): ${response.body}";
  }

  final errorMessage = decoded?['error'];
  final code = decoded?['code'];
  if (errorMessage != null && code != null) {
    if (code == 403) {
      throw "Failed to bypass Cloudflare.\n\n\nYou can try to bypass it manually in the webview \n\n\nstatusCode: 403";
    }
    throw "$errorMessage \n\n\nstatusCode: $code";
  }
}

/// A counting semaphore.
class _Gate {
  _Gate(this._max);
  final int _max;
  int _active = 0;
  final _waiting = <Completer<void>>[];

  Future<void> acquire() async {
    if (_active < _max) {
      _active++;
      return;
    }
    final c = Completer<void>();
    _waiting.add(c);
    await c.future; // the releasing call hands its slot over
  }

  void release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeAt(0).complete();
    } else {
      _active--;
    }
  }
}
