import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flower_power/models/settings.dart';
import 'package:flower_power/repositories/settings_repository.dart';
import 'package:flower_power/repositories/source_repository.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Desktop app ids used before the app got its own identity
/// (com.mattjunior039.flowerpower). Per-app data folders are named after
/// these, so their contents are moved across on first launch.
const legacyMacosBundleId = 'com.kodjodevf.flower_power';
const legacyLinuxApplicationId = 'com.kodjodevf.mangayomi';

/// Moves app data left under the legacy app id into the current one. Must run
/// before anything opens files there (window geometry, the database). Safe to
/// run every launch: once moved there is nothing left to do.
Future<void> migrateLegacyAppData() async {
  if (!Platform.isMacOS && !Platform.isLinux) return;
  try {
    final support = await getApplicationSupportDirectory();
    final legacyId = Platform.isMacOS
        ? legacyMacosBundleId
        : legacyLinuxApplicationId;
    if (p.basename(support.path) == legacyId) return;

    // Application Support (macOS) / ~/.local/share (Linux): the database,
    // window geometry, cached fonts.
    await moveDirectoryContents(
      Directory(p.join(p.dirname(support.path), legacyId)),
      support,
    );

    if (Platform.isMacOS) {
      // The built-in browser's site data and cookies (logins, Cloudflare).
      final library = p.dirname(p.dirname(support.path));
      final currentId = p.basename(support.path);
      await moveDirectoryContents(
        Directory(p.join(library, 'WebKit', legacyId)),
        Directory(p.join(library, 'WebKit', currentId)),
      );
      await _moveFileIfAbsent(
        File(p.join(library, 'HTTPStorages', '$legacyId.binarycookies')),
        File(p.join(library, 'HTTPStorages', '$currentId.binarycookies')),
      );
    }
  } catch (e) {
    // Best effort: starting with fresh data beats failing to launch. The old
    // folder is left in place, so nothing is lost.
    if (kDebugMode) debugPrint('[migration] legacy app data not moved: $e');
  }
}

/// Moves every entry of [from] into [to], skipping names [to] already has
/// (never overwrites), then removes [from] if that emptied it. Returns how
/// many entries were moved.
Future<int> moveDirectoryContents(Directory from, Directory to) async {
  if (!await from.exists()) return 0;
  await to.create(recursive: true);
  var moved = 0;
  await for (final entity in from.list(followLinks: false)) {
    final target = p.join(to.path, p.basename(entity.path));
    if (await FileSystemEntity.type(target, followLinks: false) !=
        FileSystemEntityType.notFound) {
      continue;
    }
    await entity.rename(target);
    moved++;
  }
  if (await from.list(followLinks: false).isEmpty) {
    await from.delete();
  }
  return moved;
}

Future<void> _moveFileIfAbsent(File from, File to) async {
  if (!await from.exists() || await to.exists()) return;
  await to.parent.create(recursive: true);
  await from.rename(to.path);
}

/// The Flower Power extension repo was first published from a pull-request
/// branch; it now lives on main. Point saved repo links (settings lists and
/// each installed source's repo) at main so they keep updating after the
/// branch is gone. Once rewritten there's nothing left to match.
const _oldRepoPath = '/flower-power/speed-and-extension-fixes/extensions/';
const _newRepoPath = '/flower-power/main/extensions/';

Future<void> migrateRepoUrls() async {
  String? fix(String? url) => url?.replaceFirst(_oldRepoPath, _newRepoPath);
  bool stale(Repo r) => r.jsonUrl?.contains(_oldRepoPath) ?? false;

  final settings = settingsRepository.currentOrNull;
  if (settings != null &&
      [
        ...?settings.mangaExtensionsRepo,
        ...?settings.animeExtensionsRepo,
        ...?settings.novelExtensionsRepo,
      ].any(stale)) {
    await settingsRepository.update((s) {
      for (final list in [
        s.mangaExtensionsRepo,
        s.animeExtensionsRepo,
        s.novelExtensionsRepo,
      ]) {
        for (final r in list ?? <Repo>[]) {
          r.jsonUrl = fix(r.jsonUrl);
        }
      }
    });
  }

  final sources = sourceRepository
      .getAll()
      .where((s) => s.repo != null && stale(s.repo!))
      .toList();
  if (sources.isEmpty) return;
  for (final s in sources) {
    s.repo!.jsonUrl = fix(s.repo!.jsonUrl);
  }
  await sourceRepository.putAll(sources);
}
