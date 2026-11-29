import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:flower_power/main.dart';
import 'package:flower_power/models/changed.dart';
import 'package:flower_power/models/chapter.dart';
import 'package:flower_power/models/manga.dart';
import 'package:flower_power/models/update.dart';
import 'package:flower_power/modules/more/settings/sync/providers/sync_providers.dart';
import 'package:flower_power/repositories/db_write_queue.dart';

class UpdateRepository {
  List<Update> getAll() => isar.updates.filter().idIsNotNull().findAllSync();

  List<Update> getChangedSince(int since) => isar.updates
      .filter()
      .updatedAtGreaterThan(since, include: true)
      .findAllSync();

  Update? getByClientId(int clientId) => isar.updates
      .filter()
      .clientIdEqualTo(clientId)
      .or()
      .idEqualTo(clientId)
      .findFirstSync();

  Update? findByMangaIdAndChapterName(int? mangaId, String? chapterName) => isar
      .updates
      .filter()
      .mangaIdEqualTo(mangaId)
      .chapterNameEqualTo(chapterName)
      .findFirstSync();

  // Async twin, for callers already inside an async writeTxn/writeTransactionAsync
  // — Isar rejects a sync findAllSync() call from inside an async transaction.
  Future<List<Update>> getAllAsync() =>
      isar.updates.filter().idIsNotNull().findAll();

  List<Update> getAllByMangaId(int? mangaId) =>
      isar.updates.filter().mangaIdEqualTo(mangaId).findAllSync();

  // Indexed itemType instead of traversing chapter -> manga links for every
  // row on every update write (see Update.itemType).
  Stream<List<Update>> watchByItemType(ItemType itemType) => isar.updates
      .where()
      .itemTypeEqualTo(itemType)
      .watch(fireImmediately: true);

  Future<List<Id>> getIdsByItemType(ItemType itemType) =>
      isar.updates.where().itemTypeEqualTo(itemType).idProperty().findAll();

  /// Unread updates, minus hidden item types, as a live count. The nav badge
  /// only shows a number, so this re-counts natively on change instead of
  /// deserializing every matching update (and its links) into a list.
  Stream<int> watchUnreadCountExcludingHiddenItemTypes({
    required bool hideManga,
    required bool hideAnime,
    required bool hideNovel,
  }) {
    final query = isar.updates
        .filter()
        .optional(hideManga, (q) => q.not().itemTypeEqualTo(ItemType.manga))
        .optional(hideAnime, (q) => q.not().itemTypeEqualTo(ItemType.anime))
        .optional(hideNovel, (q) => q.not().itemTypeEqualTo(ItemType.novel))
        .chapter((c) => c.not().isReadEqualTo(true))
        .build();
    return query
        .watchLazy(fireImmediately: true)
        .asyncMap((_) => query.count());
  }

  Stream<List<Update>> watchByMangaIds(List<int> mangaIds) => isar.updates
      .filter()
      .anyOf(mangaIds, (q, int id) => q.mangaIdEqualTo(id))
      .watch(fireImmediately: true);

  int countByMangaIds(List<int> mangaIds) => isar.updates
      .filter()
      .anyOf(mangaIds, (q, id) => q.mangaIdEqualTo(id))
      .countSync();

  // Notifies the sync provider for each id first (its own transaction,
  // matching the original two-step shape), then deletes the rows.
  Future<void> deleteAll(WidgetRef ref, List<int> ids) async {
    await dbWriteQueue.run(() {
      isar.writeTxnSync(() {
        for (var id in ids) {
          final clientId = isar.updates.getSync(id)?.clientId;
          ref
              .read(synchingProvider(syncId: 1).notifier)
              .addChangedPart(
                ActionType.removeUpdate,
                id,
                "{}",
                false,
                clientId: clientId,
              );
        }
      });
    });
    await dbWriteQueue.run(
      () => isar.writeTxn(() => isar.updates.deleteAll(ids)),
    );
  }

  // Sync primitive below is for callers already inside a write transaction
  // opened by transaction()/writeTransaction() — it doesn't queue on its own.
  void deleteAllByMangaIdSync(int? mangaId) =>
      isar.updates.where().mangaIdEqualTo(mangaId).deleteAllSync();

  /// Copies the manga's itemType onto rows that don't carry one yet.
  void _stampSync(Update u) {
    if (u.itemType != null || u.mangaId == null) return;
    u.itemType = isar.mangas.getSync(u.mangaId!)?.itemType;
  }

  Future<void> _stamp(Update u) async {
    if (u.itemType != null || u.mangaId == null) return;
    u.itemType = (await isar.mangas.get(u.mangaId!))?.itemType;
  }

  void putSync(Update update) {
    _stampSync(update);
    isar.updates.putSync(update);
  }

  void putAllSync(List<Update> updates) {
    updates.forEach(_stampSync);
    isar.updates.putAllSync(updates);
  }

  void clearSync() => isar.updates.clearSync();

  Future<void> putAllAsync(List<Update> updates) async {
    for (final u in updates) {
      await _stamp(u);
    }
    await isar.updates.putAll(updates);
  }

  Future<int> putAsync(Update update) async {
    await _stamp(update);
    return isar.updates.put(update);
  }

  /// Fills itemType on rows written before it existed. Runs at launch; once
  /// caught up it's a single empty indexed lookup.
  Future<void> backfillItemTypes() async {
    final missing = await isar.updates.where().itemTypeIsNull().findAll();
    if (missing.isEmpty) return;
    final mangaIds = missing.map((u) => u.mangaId).whereType<int>().toSet();
    final mangas = await isar.mangas.getAll(mangaIds.toList());
    final typeById = {
      for (final m in mangas)
        if (m != null) m.id!: m.itemType,
    };
    final fixed = <Update>[];
    for (final u in missing) {
      final type = typeById[u.mangaId];
      if (type != null) fixed.add(u..itemType = type);
    }
    if (fixed.isEmpty) return;
    await dbWriteQueue.run(
      () => isar.writeTxn(() => isar.updates.putAll(fixed)),
    );
  }

  Future<bool> deleteAsync(int id) => isar.updates.delete(id);

  // Escape hatch for update-rooted transactions too specific to name.
  Future<T> transaction<T>(FutureOr<T> Function() body) =>
      dbWriteQueue.run(body);

  // Same, but opens the write transaction too, so callers never touch isar.
  Future<T> writeTransaction<T>(T Function() body) =>
      dbWriteQueue.run(() => isar.writeTxnSync(body));

  Future<T> writeTransactionAsync<T>(Future<T> Function() body) =>
      dbWriteQueue.run(() => isar.writeTxn(body));
}

final updateRepository = UpdateRepository();
