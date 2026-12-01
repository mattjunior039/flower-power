import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flower_power/main.dart' show isar;
import 'package:flower_power/models/chapter.dart';
import 'package:flower_power/models/manga.dart';
import 'package:flower_power/models/update.dart';
import 'package:flower_power/repositories/update_repository.dart';
import 'package:isar_community/isar.dart';
import 'package:flower_power/models/settings.dart';
import 'package:flower_power/models/source.dart';
import 'package:flower_power/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:flower_power/repositories/history_repository.dart';
import 'package:flower_power/repositories/source_repository.dart';
import 'package:flower_power/services/extension_check.dart';
import 'package:flower_power/services/stale_proxy_images.dart';
import 'package:flower_power/services/fetch_sources_list.dart';
import 'package:flower_power/services/m_extension_server.dart';

/// Developer-only extension smoke test.
///
/// Enabled by launching the app binary with `FP_EXT_HEALTHCHECK=<output.json>`
/// in the environment. Every installed source is run through popular -> search
/// -> detail using the same code path as the UI, each step timed and bounded
/// by a timeout, and a JSON report is written to the given path before the
/// app exits. Has no effect when the variable is unset.
String? get extensionHealthCheckOutput => _devSetting('FP_EXT_HEALTHCHECK');

/// Dev-check settings from a `fp_dev_checks.json` file in the app's documents
/// directory (keys are the same FP_* names as the environment variables).
/// iOS doesn't expose simulator-launch environment variables to Dart's
/// Platform.environment, and devices have no way to set them, so the file is
/// the trigger there. Loaded once by [loadDevCheckSettings] before runApp;
/// the file is deleted once read so a check never runs twice by accident.
final _fileSettings = <String, String>{};

String? _devSetting(String key) {
  final v = Platform.environment[key] ?? _fileSettings[key];
  return (v == null || v.isEmpty) ? null : v;
}

Future<void> loadDevCheckSettings(
  Future<Directory> Function() documents,
) async {
  try {
    final docs = (await documents()).path;
    final file = File('$docs/fp_dev_checks.json');
    if (!await file.exists()) return;
    final decoded = jsonDecode(await file.readAsString());
    await file.delete();
    if (decoded is Map) {
      decoded.forEach((k, v) {
        if (k is! String || v is! String) return;
        // Output paths may be given relative to the documents directory:
        // on a device its absolute path isn't known from outside.
        final isPath = k.endsWith('CHECK') || k.endsWith('HEALTHCHECK');
        _fileSettings[k] = isPath && !v.startsWith('/') ? '$docs/$v' : v;
      });
    }
  } catch (_) {}
}

/// FP_EXT_STEP_TIMEOUT: seconds per step (default 45). On iOS, loads
/// queue one at a time, so time spent waiting counts against it.
Duration get _stepTimeout => Duration(
  seconds: int.tryParse(_devSetting('FP_EXT_STEP_TIMEOUT') ?? '') ?? 45,
);
const _defaultConcurrency = 4;

/// FP_EXT_CONCURRENCY: how many sources to check at once (default 4).
/// FP_EXT_ENGINE: only sources of this engine (e.g. "mihon").
int get _concurrency =>
    int.tryParse(_devSetting('FP_EXT_CONCURRENCY') ?? '') ?? _defaultConcurrency;

/// FP_INSTALL_REPO=<index url>: before checking, install every manga source
/// from that repo through the normal install path (as tapping Install does).
Future<void> _installFromRepo(WidgetRef ref, String url) async {
  final repo = Repo(jsonUrl: url);
  final proxy = ref.read(androidProxyServerStateProvider);
  // Lists the repo's sources (adds them, not installed)...
  for (final type in [ItemType.manga, ItemType.anime]) {
    await fetchSourcesList(
      refresh: true,
      androidProxyServer: proxy,
      autoUpdateExtensions: false,
      itemType: type,
      repo: repo,
    );
  }
  // ...then installs each one.
  final name = _devSetting('FP_EXT_NAME');
  final listed = SourceRepository().getAll().where(
    (s) =>
        s.repo?.jsonUrl == url &&
        s.isAdded != true &&
        (name == null || (s.name ?? '').contains(name)),
  );
  for (final s in listed) {
    await fetchSourcesList(
      id: s.id,
      refresh: true,
      androidProxyServer: proxy,
      autoUpdateExtensions: false,
      itemType: s.itemType,
      repo: repo,
    );
  }
}

Future<void> runExtensionHealthCheck(WidgetRef ref, String outPath) async {
  final installRepo = _devSetting('FP_INSTALL_REPO');
  if (installRepo != null) {
    try {
      await _installFromRepo(ref, installRepo);
    } catch (e, st) {
      await File('$outPath.install-error.txt').writeAsString('$e\n$st');
    }
  }
  final started = DateTime.now();
  final sources = SourceRepository()
      .getAllOrInstalled(installedOnly: true)
      .where((s) => s.isLocal != true && !(s.name == 'local' && s.lang == ''))
      .where((s) {
        final engine = _devSetting('FP_EXT_ENGINE');
        return engine == null || s.sourceCodeLanguage.name == engine;
      })
      .where((s) {
        // FP_EXT_NAME: only sources whose name contains this text.
        final name = _devSetting('FP_EXT_NAME');
        return name == null || (s.name ?? '').contains(name);
      })
      .toList();

  // Mihon sources need the local extension server.
  if (sources.any((s) => s.sourceCodeLanguage == SourceCodeLanguage.mihon)) {
    // FP_EXT_NO_SERVER_WAIT=1: don't wait for the server to come up first,
    // like a user opening an extension right after launch.
    final start = MExtensionServerPlatform(ref).startServer();
    if (_devSetting('FP_EXT_NO_SERVER_WAIT') == null) {
      try {
        await start;
      } catch (_) {}
    }
  }
  final proxy = ref.read(androidProxyServerStateProvider);

  final results = <Map<String, dynamic>>[];
  final queue = [...sources];
  Future<void> worker() async {
    while (queue.isNotEmpty) {
      final s = queue.removeAt(0);
      results.add(await _checkSource(s, proxy));
      await _write(outPath, started, sources.length, results, done: false);
    }
  }

  await Future.wait(List.generate(_concurrency, (_) => worker()));
  await _write(outPath, started, sources.length, results, done: true);
}

Future<Map<String, dynamic>> _checkSource(Source s, String proxy) async {
  final c = await checkExtension(
    s,
    proxyServer: proxy,
    stepTimeout: _stepTimeout,
  );
  final r = <String, dynamic>{
    'name': s.name,
    'lang': s.lang,
    'type': s.itemType.name,
    'engine': s.sourceCodeLanguage.name,
    'version': s.version,
    'baseUrl': s.baseUrl,
    'cloudflare': s.hasCloudflare ?? false,
    'issue': c.issue.name,
    if (c.searchQuery != null) 'searchQuery': c.searchQuery,
  };
  c.ms.forEach((step, ms) => r['${step}Ms'] = ms);
  c.errors.forEach((step, e) => r['${step}Error'] = e);
  const countKeys = {
    'popular': 'popularCount',
    'search': 'searchCount',
    'detail': 'chapterCount',
    'video': 'videoCount',
  };
  c.counts.forEach((step, n) => r[countKeys[step]!] = n);
  r['status'] = switch (c.issue) {
    ExtensionIssue.none =>
      c.errors.isNotEmpty || (c.counts['search'] ?? 0) == 0 ? 'partial' : 'ok',
    ExtensionIssue.empty => 'empty',
    _ => 'fail',
  };
  return r;
}

String _short(Object e) {
  final s = e is TimeoutException
      ? 'timeout after ${_stepTimeout.inSeconds}s'
      : e.toString();
  return s.length > 300 ? '${s.substring(0, 300)}…' : s;
}

Future<void> _write(
  String path,
  DateTime started,
  int total,
  List<Map<String, dynamic>> results, {
  required bool done,
}) async {
  final f = File(path);
  await f.parent.create(recursive: true);
  await f.writeAsString(
    const JsonEncoder.withIndent('  ').convert({
      'done': done,
      'startedAt': started.toIso8601String(),
      'elapsedMs': DateTime.now().difference(started).inMilliseconds,
      'total': total,
      'checked': results.length,
      'results': results,
    }),
  );
}

/// Developer-only reproduction of the extension "Update" button.
///
/// Enabled with `FP_EXT_UPDATECHECK=<output.json>` and optionally
/// `FP_EXT_UPDATECHECK_MATCH=<comma-separated substrings of repo URLs>`.
/// For each installed source from a matching repo, runs the same
/// `fetchSourcesList(id: ...)` call the Update button makes, against every
/// configured repo of that item type, and records what happened.
String? get extensionUpdateCheckOutput => _devSetting('FP_EXT_UPDATECHECK');

Future<void> runExtensionUpdateCheck(WidgetRef ref, String outPath) async {
  final match = (_devSetting('FP_EXT_UPDATECHECK_MATCH') ?? '')
      .split(',')
      .map((e) => e.trim().toLowerCase())
      .where((e) => e.isNotEmpty)
      .toList();
  final repo = SourceRepository();
  final sources = repo.getAllOrInstalled(installedOnly: true).where((s) {
    final url = (s.repo?.jsonUrl ?? '').toLowerCase();
    return match.isEmpty || match.any(url.contains);
  }).toList();

  final proxy = ref.read(androidProxyServerStateProvider);
  try {
    await MExtensionServerPlatform(ref).startServer();
  } catch (_) {}

  final results = <Map<String, dynamic>>[];
  final started = DateTime.now();
  for (final s in sources) {
    final r = <String, dynamic>{
      'name': s.name,
      'lang': s.lang,
      'id': s.id,
      'type': s.itemType.name,
      'engine': s.sourceCodeLanguage.name,
      'repo': s.repo?.jsonUrl,
      'versionBefore': s.version,
      'versionLastBefore': s.versionLast,
    };
    final repos = ref.read(extensionsRepoStateProvider(s.itemType));
    r['configuredRepos'] = repos.map((e) => e.jsonUrl).toList();
    r['sourceRepoConfigured'] = repos.any((e) => e.jsonUrl == s.repo?.jsonUrl);
    final attempts = <Map<String, dynamic>>[];
    for (final rp in repos) {
      final a = <String, dynamic>{'repo': rp.jsonUrl};
      final sw = Stopwatch()..start();
      try {
        await fetchSourcesList(
          id: s.id,
          refresh: true,
          androidProxyServer: proxy,
          autoUpdateExtensions: false,
          itemType: s.itemType,
          repo: rp,
        ).timeout(const Duration(seconds: 120));
        a['ok'] = true;
      } catch (e) {
        a['error'] = _short(e);
      }
      a['ms'] = sw.elapsedMilliseconds;
      attempts.add(a);
    }
    r['attempts'] = attempts;
    final after = repo.getById(s.id!);
    r['versionAfter'] = after?.version;
    r['versionLastAfter'] = after?.versionLast;
    r['codeLenBefore'] = s.sourceCode?.length;
    r['codeLenAfter'] = after?.sourceCode?.length;
    r['updated'] = after?.version != s.version;
    results.add(r);
    await _write(outPath, started, sources.length, results, done: false);
  }
  await _write(outPath, started, sources.length, results, done: true);
}

/// Developer-only: `FP_DB_CHECK=<output.json>` compares the indexed
/// Update.itemType queries against the chapter -> manga link traversal they
/// replaced, per item type, after running the itemType backfill.
String? get dbCheckOutput => _devSetting('FP_DB_CHECK');

Future<void> runDbCheck(String outPath) async {
  await updateRepository.backfillItemTypes();
  final out = <String, dynamic>{};
  for (final type in ItemType.values) {
    final viaIndex = (await updateRepository.getIdsByItemType(type)).toSet();
    final viaLinks =
        (await isar.updates
                .filter()
                .chapter((q) => q.manga((q) => q.itemTypeEqualTo(type)))
                .idProperty()
                .findAll())
            .toSet();
    out[type.name] = {
      'index': viaIndex.length,
      'links': viaLinks.length,
      'onlyIndex': viaIndex.difference(viaLinks).length,
      'onlyLinks': viaLinks.difference(viaIndex).length,
    };
  }
  out['stillMissingItemType'] = await isar.updates
      .where()
      .itemTypeIsNull()
      .count();
  out['total'] = await isar.updates.count();
  await File(outPath)
      .writeAsString(const JsonEncoder.withIndent('  ').convert(out));
}

/// Developer-only: `FP_COVER_CHECK=<output.json>` tries the stale-cover
/// refresh on every library entry whose cover is an extension-server proxy
/// link, after starting the extension server, and records what happened.
String? get coverCheckOutput => _devSetting('FP_COVER_CHECK');

Future<void> runCoverCheck(WidgetRef ref, String outPath) async {
  try {
    await MExtensionServerPlatform(ref).startServer();
  } catch (_) {}
  final rows = <Map<String, dynamic>>[];
  final mangas = await isar.mangas
      .filter()
      .imageUrlStartsWith('http://127.0.0.1:')
      .findAll();
  for (final m in mangas) {
    final before = m.imageUrl!;
    final sw = Stopwatch()..start();
    final fresh = await refreshStaleProxyImage(
      before,
    ).timeout(const Duration(seconds: 60), onTimeout: () => null);
    final after = (await isar.mangas.get(m.id!))?.imageUrl;
    String? fetch;
    if (after != null) {
      try {
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 10);
        final res = await client
            .getUrl(Uri.parse(withCurrentServerPort(after)))
            .then((r) => r.close())
            .timeout(const Duration(seconds: 20));
        fetch = 'HTTP ${res.statusCode} ${res.headers.contentType}';
        await res.drain<void>();
      } catch (e) {
        fetch = e.toString();
      }
    }
    rows.add({
      'name': m.name,
      'source': m.source,
      'favorite': m.favorite,
      'before': before,
      'fresh': fresh,
      'after': after,
      'fetchAfter': fetch,
      'ms': sw.elapsedMilliseconds,
    });
    await File(outPath).writeAsString(jsonEncode({'partial': true, 'entries': rows}));
  }
  await File(outPath).writeAsString(
    const JsonEncoder.withIndent('  ').convert({
      'server': ref.read(androidProxyServerStateProvider),
      'entries': rows,
    }),
  );
}

/// Developer-only: `FP_RESET` (comma-separated) cleans up a test install:
/// `anime-extensions` uninstalls every installed anime extension (the same
/// way the Uninstall button does), `history` deletes all history.
String? get devResetOutput => _devSetting('FP_RESET');

Future<void> runDevReset(WidgetRef ref, String what, String reportPath) async {
  final parts = what.split(',').map((e) => e.trim()).toSet();
  final report = <String, int>{};
  if (parts.contains('anime-extensions')) {
    final anime = SourceRepository()
        .getAllOrInstalled(installedOnly: true)
        .where((s) => s.itemType == ItemType.anime)
        .toList();
    for (final s in anime) {
      await sourceRepository.uninstall(ref, s);
    }
    report['animeExtensionsUninstalled'] = anime.length;
    report['animeExtensionsStillInstalled'] = SourceRepository()
        .getAllOrInstalled(installedOnly: true)
        .where((s) => s.itemType == ItemType.anime)
        .length;
  }
  if (parts.contains('history')) {
    final ids = (await historyRepository.getAllAsync())
        .map((h) => h.id!)
        .toList();
    await historyRepository.deleteAll(ids);
    report['historyDeleted'] = ids.length;
    report['historyLeft'] = (await historyRepository.getAllAsync()).length;
  }
  await File(reportPath).writeAsString(jsonEncode(report));
}
