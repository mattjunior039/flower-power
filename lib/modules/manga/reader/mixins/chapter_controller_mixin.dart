import 'package:flower_power/models/chapter.dart';
import 'package:flower_power/models/history.dart';
import 'package:flower_power/models/manga.dart';
import 'package:flower_power/models/settings.dart';
import 'package:flower_power/repositories/history_repository.dart';
import 'package:flower_power/repositories/manga_repository.dart';
import 'package:flower_power/repositories/settings_repository.dart';
import 'package:flower_power/utils/extensions/manga_extensions.dart';

/// Shared navigation and history logic used by [ReaderController],
/// [NovelReaderController], and [AnimeStreamController].
///
/// Concrete classes must satisfy the single abstract member [chapter].
/// The Riverpod-generated base class already exposes the build parameter as a
/// getter, so no extra boilerplate is needed in normal cases.
///
/// [incognitoMode] and [getIsarSetting] are concrete in the mixin but can be
/// overridden — [ReaderController] overrides [getIsarSetting] to add caching.
mixin ChapterControllerMixin {
  // ---------------------------------------------------------------------------
  // Contract – provided by the Riverpod-generated superclass
  // ---------------------------------------------------------------------------

  /// The current chapter or episode.
  Chapter get chapter;

  // ---------------------------------------------------------------------------
  // Basic helpers
  // ---------------------------------------------------------------------------

  Manga getManga() => chapter.manga.value!;

  // Declared as a getter so concrete classes can override with a `final` field
  // (which is more efficient since incognito status never changes mid-session).
  bool get incognitoMode => settingsRepository.current.incognitoMode!;

  bool get hasNextChapter {
    final idx = getChapterIndex();
    return idx.$1 < getChaptersLength(idx.$2) - 1;
  }

  bool get hasPreviousChapter => getChapterIndex().$1 > 0;

  Settings getIsarSetting() => settingsRepository.current;

  String getMangaName() => getManga().name!;
  String getSourceName() => getManga().source!;
  String getChapterTitle() => chapter.name!;

  // ---------------------------------------------------------------------------
  // Chapter / episode navigation
  // ---------------------------------------------------------------------------

  (int, bool) getChapterIndex() => _chapterIndexWithOffset(0);
  Chapter getPrevChapter() => _chapterWithOffset(-1);
  Chapter getNextChapter() => _chapterWithOffset(1);

  /// The chapter [n] after this one in reading order, or null past the end.
  Chapter? chapterAhead(int n) {
    try {
      return _chapterWithOffset(n);
    } on RangeError {
      return null;
    }
  }

  /// Finds this [chapter] in either the filtered list or the raw list and
  /// returns [index + offset]. The boolean indicates whether the filtered list
  /// was used (true) or the full list (false).
  (int, bool) _chapterIndexWithOffset(int offset) {
    final manga = getManga();

    int? findIn(List<Chapter> list) {
      for (var i = 0; i < list.length; i++) {
        if (list[i].id == chapter.id) return i + offset;
      }
      return null;
    }

    final index = findIn(manga.getChapterListForReading());
    if (index != null) return (index, true);
    // Fallback to raw list if chapter was filtered out.
    final all = manga.chapters.toList();
    return (findIn(all)!, false);
  }

  Chapter _chapterWithOffset(int offset) {
    final idx = _chapterIndexWithOffset(offset);
    final list = idx.$2
        ? getManga().getChapterListForReading()
        : getManga().chapters.toList();
    if (idx.$1 < 0 || idx.$1 >= list.length) {
      throw RangeError('No chapter at offset $offset from ${chapter.id}');
    }
    return list[idx.$1];
  }

  int getChaptersLength(bool isInFilterList) => isInFilterList
      ? getManga().getChapterListForReading().length
      : getManga().chapters.length;

  // ---------------------------------------------------------------------------
  // History
  // ---------------------------------------------------------------------------

  /// Writes a history entry for the current chapter/episode and bumps the
  /// parent manga/anime's [lastRead] timestamp.
  ///
  /// [elapsedSeconds] accumulates watch/reading time; pass 0 to skip that
  /// field (the caller is responsible for tracking wall-clock deltas).
  Future<void> setHistoryUpdate({int elapsedSeconds = 0}) async {
    if (incognitoMode) return;
    final manga = getManga();

    final m = chapter.manga.value!;
    m.lastRead = DateTime.now().millisecondsSinceEpoch;
    await mangaRepository.save(m);

    final isEmpty = historyRepository.isEmptyForManga(manga.id);

    final History history;
    if (isEmpty) {
      history = History(
        mangaId: manga.id,
        date: DateTime.now().millisecondsSinceEpoch.toString(),
        itemType: manga.itemType,
        chapterId: chapter.id,
      )..chapter.value = chapter;
    } else {
      history = historyRepository.findFirstByMangaId(manga.id)!
        ..chapterId = chapter.id
        ..chapter.value = chapter
        ..date = DateTime.now().millisecondsSinceEpoch.toString();
    }

    if (elapsedSeconds > 0) {
      history.readingTimeSeconds =
          (history.readingTimeSeconds ?? 0) + elapsedSeconds;
    }
    await historyRepository.save(history);
  }
}
