import 'package:flower_power/models/source.dart';
import 'package:flower_power/repositories/source_repository.dart';

/// Looks up one source without loading the whole table: a primary-key get
/// when the id is known, otherwise a native-side name+lang query. Called from
/// widget builds (headers, covers, reader), so it must stay cheap.
Source? getSource(
  String lang,
  String name,
  int? sourceId, {
  bool installedOnly = false,
}) {
  try {
    if (sourceId != null) {
      final byId = sourceRepository.getById(sourceId);
      if (byId != null &&
          byId.sourceCode != null &&
          (!installedOnly || (byId.isActive == true && byId.isAdded == true))) {
        return byId;
      }
      // The exact id is gone - e.g. the same source got reinstalled from a
      // different repo (flower_power-native vs. Mihon/ApkBridge), which
      // generates a different id for what's still the same source. Fall
      // back to matching by name+lang among what's actually installed,
      // same as when a manga was never bound to a source id at all.
    }
    return sourceRepository.findWithCodeByNameAndLang(
      name,
      lang,
      installedOnly: installedOnly,
    );
  } catch (_) {
    return null;
  }
}
