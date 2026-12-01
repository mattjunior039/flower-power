import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flower_power/utils/app_identity_migration.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('identity_migration'));
  tearDown(() => root.deleteSync(recursive: true));

  Directory dir(String name) => Directory(p.join(root.path, name));

  test('moves the database and settings into the new app folder', () async {
    final legacy = dir('com.kodjodevf.flower_power');
    File(p.join(legacy.path, 'Flower Power', 'databases', 'flower_powerDb.isar'))
      ..createSync(recursive: true)
      ..writeAsStringSync('db');
    File(p.join(legacy.path, 'window_geometry.json')).writeAsStringSync('{}');
    final current = dir('com.mattjunior039.flowerpower');

    expect(await moveDirectoryContents(legacy, current), 2);

    final db = File(
      p.join(current.path, 'Flower Power', 'databases', 'flower_powerDb.isar'),
    );
    expect(db.readAsStringSync(), 'db');
    expect(File(p.join(current.path, 'window_geometry.json')).existsSync(), isTrue);
    expect(legacy.existsSync(), isFalse, reason: 'emptied legacy folder removed');
  });

  test('never overwrites what the new folder already has', () async {
    final legacy = dir('old')..createSync();
    File(p.join(legacy.path, 'window_geometry.json')).writeAsStringSync('old');
    File(p.join(legacy.path, 'font.ttf')).writeAsStringSync('font');
    final current = dir('new')..createSync();
    File(p.join(current.path, 'window_geometry.json')).writeAsStringSync('new');

    expect(await moveDirectoryContents(legacy, current), 1);

    expect(
      File(p.join(current.path, 'window_geometry.json')).readAsStringSync(),
      'new',
    );
    expect(File(p.join(current.path, 'font.ttf')).existsSync(), isTrue);
    expect(
      File(p.join(legacy.path, 'window_geometry.json')).existsSync(),
      isTrue,
      reason: 'the skipped file stays in the legacy folder, not deleted',
    );
  });

  test('does nothing without a legacy folder', () async {
    expect(await moveDirectoryContents(dir('missing'), dir('new')), 0);
    expect(dir('new').existsSync(), isFalse);
  });
}
