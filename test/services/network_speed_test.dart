import 'package:flutter_test/flutter_test.dart';
import 'package:flower_power/services/network_speed.dart';

void main() {
  setUp(NetworkSpeed.reset);

  test('starts modest until something has been measured', () {
    expect(NetworkSpeed.recommendedConcurrency, 2);
    expect(NetworkSpeed.isSlow, isFalse);
  });

  test('a weak connection downloads one page at a time', () {
    // 200 KB in 2 s = 100 KB/s.
    NetworkSpeed.record(200 * 1024, 2000);
    expect(NetworkSpeed.isSlow, isTrue);
    expect(NetworkSpeed.recommendedConcurrency, 1);
  });

  test('a fast connection downloads several at once', () {
    // 1 MB in 250 ms = 4 MB/s.
    NetworkSpeed.record(1024 * 1024, 250);
    expect(NetworkSpeed.recommendedConcurrency, 4);
  });

  test('tiny responses measure latency, not bandwidth, so are ignored', () {
    NetworkSpeed.record(5 * 1024, 2000);
    expect(NetworkSpeed.bytesPerSecond, isNull);
  });

  test('parallel downloads count towards total throughput', () {
    NetworkSpeed.begin();
    NetworkSpeed.begin();
    NetworkSpeed.begin();
    // Each of 3 parallel downloads sees 100 KB/s -> ~300 KB/s in total.
    NetworkSpeed.record(200 * 1024, 2000);
    expect(NetworkSpeed.bytesPerSecond, closeTo(300 * 1024, 1));
    expect(NetworkSpeed.recommendedConcurrency, 2);
  });

  test('one outlier does not swing the estimate', () {
    for (var i = 0; i < 5; i++) {
      NetworkSpeed.record(200 * 1024, 2000); // ~100 KB/s
    }
    NetworkSpeed.record(4 * 1024 * 1024, 500); // one 8 MB/s burst
    expect(NetworkSpeed.recommendedConcurrency, lessThan(4));
  });
}
