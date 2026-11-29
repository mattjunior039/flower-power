import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flower_power/models/chapter.dart';
import 'package:flower_power/modules/manga/download/providers/download_gate.dart';
import 'package:flower_power/modules/manga/download/providers/download_provider.dart';
import 'package:flower_power/modules/more/settings/downloads/providers/downloads_state_provider.dart';
import 'package:flower_power/repositories/download_repository.dart';
import 'package:flower_power/repositories/settings_repository.dart';

/// How many upcoming chapters to download in the background while reading
/// (0 = off).
final downloadAheadChaptersProvider =
    NotifierProvider<DownloadAheadChapters, int>(DownloadAheadChapters.new);

class DownloadAheadChapters extends Notifier<int> {
  static const options = [0, 1, 2, 3];

  @override
  int build() => settingsRepository.current.downloadAheadChapters ?? 0;

  void set(int value) {
    state = value;
    settingsRepository.update((s) => s.downloadAheadChapters = value);
  }
}

/// Queues the next chapters after the one being read for download, so
/// turning to them is instant and reading carries on if the signal drops.
/// [chapterAhead] returns the chapter n after the current one (or null).
/// Skips chapters already downloaded or queued, local archives, and, with
/// "Only on Wi-Fi" set, everything while off Wi-Fi (silently: this runs on
/// its own, so it shouldn't pop up the manual-download warning).
Future<void> downloadAheadWhileReading(
  WidgetRef ref, {
  required bool isLocal,
  required Chapter? Function(int n) chapterAhead,
}) async {
  final count = ref.read(downloadAheadChaptersProvider);
  if (count <= 0 || isLocal) return;
  if (ref.read(onlyOnWifiStateProvider)) {
    final connectivity = await Connectivity().checkConnectivity();
    final onWifi =
        connectivity.contains(ConnectivityResult.wifi) ||
        connectivity.contains(ConnectivityResult.ethernet);
    if (!onWifi) return;
  }
  for (var n = 1; n <= count; n++) {
    final chapter = chapterAhead(n);
    if (chapter?.id == null) break;
    final id = chapter!.id!;
    if (isDownloadScheduled(id)) continue;
    if (downloadRepository.getById(id)?.isDownload == true) continue;
    ref.read(downloadChapterProvider(chapter: chapter));
  }
}
