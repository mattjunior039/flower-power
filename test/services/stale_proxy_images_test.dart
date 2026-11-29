import 'package:flutter_test/flutter_test.dart';
import 'package:flower_power/services/stale_proxy_images.dart';

void main() {
  const proxy = 'http://127.0.0.1:62892/image/8730f664-e0d2-4028-8a16-9df37f0f575b';

  test('recognises extension-server proxy images only', () {
    expect(isExtensionServerImageUrl(proxy), isTrue);
    expect(isExtensionServerImageUrl('http://localhost:5000/image/abc'), isTrue);
    expect(isExtensionServerImageUrl('https://hianime.at/storage/naruto.webp'), isFalse);
    expect(isExtensionServerImageUrl('http://127.0.0.1:5000/dalvik'), isFalse);
  });

  test('cache key ignores the port, so it survives server restarts', () {
    expect(
      normalizeImageCacheUrl(proxy),
      normalizeImageCacheUrl(proxy.replaceFirst('62892', '51967')),
    );
    expect(
      normalizeImageCacheUrl('https://example.org/a.jpg'),
      'https://example.org/a.jpg',
    );
  });
}
