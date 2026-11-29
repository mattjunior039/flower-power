/// A running estimate of how fast images actually download, used to adapt
/// how many pages the reader fetches at once.
///
/// On a weak connection, downloading several pages in parallel splits the
/// little bandwidth there is, so the page being looked at arrives several
/// times later than it would alone. On a fast one, more parallel downloads
/// hide per-request latency. The estimate comes from real page downloads
/// (time from request to last byte), smoothed so one outlier doesn't swing it.
class NetworkSpeed {
  NetworkSpeed._();

  /// Smoothed throughput in bytes per second; null until something large
  /// enough has been downloaded to judge.
  static double? _bytesPerSecond;

  /// Ignore tiny responses (icons, thumbnails): they measure latency, not
  /// bandwidth.
  static const _minSampleBytes = 40 * 1024;

  static const _weight = 0.3; // how much a new sample moves the estimate

  static double? get bytesPerSecond => _bytesPerSecond;

  /// Downloads in flight. Parallel downloads share the connection, so one
  /// download's speed times how many ran alongside it approximates the
  /// connection's total throughput.
  static int _active = 0;
  static void begin() => _active++;
  static void end() => _active = _active > 0 ? _active - 1 : 0;

  static void record(int bytes, int elapsedMs) {
    if (bytes < _minSampleBytes || elapsedMs <= 0) return;
    final sample = bytes * 1000 / elapsedMs * (_active < 1 ? 1 : _active);
    final current = _bytesPerSecond;
    if (current == null) {
      _bytesPerSecond = sample;
      return;
    }
    // A single burst (a cached/CDN-hot page) or stall shouldn't swing the
    // estimate: limit how far one sample can pull it.
    final bounded = sample.clamp(current / 3, current * 3);
    _bytesPerSecond = current + _weight * (bounded - current);
  }

  /// How many pages to download at once for the current estimate.
  static int get recommendedConcurrency {
    final bps = _bytesPerSecond;
    if (bps == null) return 2; // unknown: modest until measured
    if (bps < 150 * 1024) return 1; // weak mobile data
    if (bps < 600 * 1024) return 2;
    if (bps < 2 * 1024 * 1024) return 3;
    return 4;
  }

  /// Whether the connection is currently weak.
  static bool get isSlow =>
      (_bytesPerSecond ?? double.infinity) < 150 * 1024;

  /// For tests.
  static void reset() {
    _bytesPerSecond = null;
    _active = 0;
  }
}
