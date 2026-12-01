import 'package:flutter_test/flutter_test.dart';
import 'package:fixnum/fixnum.dart';
import 'package:protobuf/protobuf.dart';
import 'package:flower_power/models/proto/mihon_extension_store.pb.dart';
import 'package:flower_power/services/extension_store_service.dart';

/// Builds an index item the way current Mihon stores do: sources in field 9,
/// with field 8 reused as a varint flag.
List<int> _currentFormatItem() {
  final src = ExtensionStoreSource()
    ..id = Int64(8542735178285060053)
    ..name = 'AnimeOnsen'
    ..language = 'all'
    ..homeUrl = 'https://example.org';
  final w = CodedBufferWriter()
    ..writeField(1, PbFieldType.OS, 'Aniyomi: AnimeOnsen')
    ..writeField(
      2,
      PbFieldType.OS,
      'eu.kanade.tachiyomi.animeextension.all.animeonsen',
    )
    ..writeField(
      3,
      PbFieldType.OM,
      ExtensionStoreResources()..apkUrl = 'apk/animeonsen-v16.12.apk',
    )
    ..writeField(6, PbFieldType.OS, '16.12')
    ..writeField(8, PbFieldType.O3, 1)
    ..writeField(9, PbFieldType.OM, src);
  return w.toBuffer();
}

void main() {
  test('reads sources from field 9 of the current store format', () {
    final list = CodedBufferWriter()
      ..writeField(1, PbFieldType.OY, _currentFormatItem());
    final store = CodedBufferWriter()
      ..writeField(1, PbFieldType.OS, 'Repo')
      ..writeField(101, PbFieldType.OY, list.toBuffer());

    final sources = ExtensionStoreService.parseProtobufForTest(
      'https://example.org/index.pb',
      store.toBuffer(),
    );

    expect(sources, hasLength(1));
    expect(sources.single.name, 'AnimeOnsen');
    expect(sources.single.version, '16.12');
    expect(
      sources.single.sourceCodeUrl,
      'https://example.org/apk/animeonsen-v16.12.apk',
    );
  });

  test('still reads sources from field 8 of the older format', () {
    final item = ExtensionStoreItem()
      ..name = 'Old'
      ..packageName = 'eu.kanade.tachiyomi.animeextension.en.old'
      ..versionName = '1.4'
      ..sources.add(
        ExtensionStoreSource()
          ..id = Int64(42)
          ..name = 'Old'
          ..language = 'en',
      );
    final store = NetworkExtensionStore()
      ..name = 'Repo'
      ..extensionList = (ExtensionStoreExtensionList()..extensions.add(item));

    final sources = ExtensionStoreService.parseProtobufForTest(
      'https://example.org/index.pb',
      store.writeToBuffer(),
    );
    expect(sources.single.name, 'Old');
  });
}
