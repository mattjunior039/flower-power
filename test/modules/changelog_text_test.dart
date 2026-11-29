import 'package:flutter_test/flutter_test.dart';
import 'package:flower_power/modules/more/about/providers/download_file_screen.dart';

void main() {
  test('markdown in the changelog becomes readable plain text', () {
    expect(plainChangelogLine('### Faster'), 'Faster');
    expect(
      plainChangelogLine('- **New: Check extensions** (Settings → Browse).'),
      '• New: Check extensions (Settings → Browse).',
    );
    expect(
      plainChangelogLine('- installs as `com.mattjunior039.flowerpower`'),
      '• installs as com.mattjunior039.flowerpower',
    );
    expect(plainChangelogLine('Plain line'), 'Plain line');
  });
}
