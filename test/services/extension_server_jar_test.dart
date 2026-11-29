import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flower_power/modules/more/settings/browse/extension_server/extension_server_utils.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ext_server_jar'));
  tearDown(() => dir.deleteSync(recursive: true));

  File jar(String name) => File(p.join(dir.path, name))..writeAsStringSync('x');

  test('picks the newest jar, not whichever is listed first', () async {
    jar('MExtensionServer-v1.0.7-r1.jar');
    final newest = jar('MExtensionServer-v1.1.1-r1.jar');
    jar('MExtensionServer-v1.0.9-r1.jar');
    expect(await findExtensionServerJar(dir), newest.path);
  });

  test('keeps the configured jar while it exists', () async {
    final old = jar('MExtensionServer-v1.0.7-r1.jar');
    jar('MExtensionServer-v1.1.1-r1.jar');
    expect(await resolveExtensionServerJar(old.path), old.path);
  });

  test('follows the jar when the configured one is gone', () async {
    final renamed = jar('MExtensionServer-v1.1.1-r1.jar');
    final missing = p.join(dir.path, 'MExtensionServer-v1.0.7-r1.jar');
    expect(await resolveExtensionServerJar(missing), renamed.path);
  });

  test('returns null with nothing configured or nothing to find', () async {
    expect(await resolveExtensionServerJar(null), isNull);
    expect(await resolveExtensionServerJar(p.join(dir.path, 'x.jar')), isNull);
  });
}
