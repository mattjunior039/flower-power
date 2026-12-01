import 'package:flower_power/eval/interface.dart';
import 'package:flower_power/models/source.dart';

import 'dart/service.dart';
import 'javascript/service.dart';
import 'mihon/service.dart';
import 'lnreader/service.dart';
import 'aidoku/service.dart';

ExtensionService getExtensionService(Source source, String androidProxyServer) {
  return switch (source.sourceCodeLanguage) {
    SourceCodeLanguage.dart => DartExtensionService(source),
    SourceCodeLanguage.javascript => JsExtensionService(source),
    SourceCodeLanguage.mihon => MihonExtensionService(
      source,
      androidProxyServer,
    ),
    SourceCodeLanguage.lnreader => LNReaderExtensionService(source),
    SourceCodeLanguage.aidoku => AidokuExtensionService(source),
  };
}

/// Creating an extension service evaluates the entire extension source, which
/// is far too slow for UI-thread paths (headers, filters, preferences, ...).
/// This keeps a small pool of live services keyed by source version so those
/// paths pay the spin-up cost once. Returned instances are shared — callers
/// must NOT dispose them; evicted instances are disposed here.
const _cachedServiceLimit = 6;
final _serviceCache = <String, ExtensionService>{};

ExtensionService getCachedExtensionService(
  Source source,
  String androidProxyServer,
) {
  final key = _serviceKey(source, androidProxyServer);
  final cached = _serviceCache.remove(key);
  if (cached != null) {
    _serviceCache[key] = cached; // re-insert as most recently used
    return cached;
  }
  final service = getExtensionService(source, androidProxyServer);
  _serviceCache[key] = service;
  if (_serviceCache.length > _cachedServiceLimit) {
    _serviceCache.remove(_serviceCache.keys.first)?.dispose();
  }
  return service;
}

/// Warm, idle services ready to be borrowed, keyed like [_serviceCache].
/// Building a service evaluates the whole extension source synchronously on
/// the calling isolate, so doing it for every popular/search/detail call made
/// each one pay the full spin-up and stalled the UI. A service is only ever
/// used by one call at a time (borrowed, then returned), so calls on the same
/// source never share interpreter state, and nothing is disposed mid-call.
const _idleServiceLimit = 12;
final _idleServices = <String, List<ExtensionService>>{};
int _idleCount = 0;

/// Everything a live service snapshots at construction: the code, plus the
/// source fields that can change without a version bump (base URL overrides,
/// Mihon preference values, headers). Any change yields a fresh service.
String _serviceKey(Source source, String proxyServer) => [
  source.id,
  source.version,
  source.sourceCode?.hashCode,
  Object.hash(
    source.baseUrl,
    source.apiUrl,
    source.headers,
    source.preferenceList,
  ),
  proxyServer,
].join('|');

ExtensionService _borrowService(String key, Source source, String proxy) {
  final idle = _idleServices[key];
  if (idle != null && idle.isNotEmpty) {
    _idleCount--;
    final service = idle.removeLast();
    if (idle.isEmpty) _idleServices.remove(key);
    return service;
  }
  return getExtensionService(source, proxy);
}

void _returnService(String key, ExtensionService service) {
  // Re-insert the key so map order tracks recency (LRU eviction below).
  final idle = _idleServices.remove(key) ?? <ExtensionService>[];
  idle.add(service);
  _idleServices[key] = idle;
  _idleCount++;
  while (_idleCount > _idleServiceLimit && _idleServices.isNotEmpty) {
    final oldestKey = _idleServices.keys.first;
    final list = _idleServices[oldestKey]!;
    list.removeAt(0).dispose();
    _idleCount--;
    if (list.isEmpty) _idleServices.remove(oldestKey);
  }
}

Future<T> withExtensionService<T>(
  Source source,
  String proxyServer,
  Future<T> Function(ExtensionService service) action,
) async {
  final key = _serviceKey(source, proxyServer);
  final service = _borrowService(key, source, proxyServer);
  var healthy = false;
  try {
    final result = await action(service);
    healthy = true;
    return result;
  } finally {
    // A failed call may leave the runtime in an odd state; don't reuse it.
    if (healthy) {
      _returnService(key, service);
    } else {
      service.dispose();
    }
  }
}
