import 'package:isar_community/isar.dart';
import 'package:flower_power/models/chapter.dart';
import 'package:flower_power/models/manga.dart';
part 'update.g.dart';

@collection
@Name("Update")
class Update {
  Id? id;

  @Index()
  int? clientId;

  @Index()
  int? mangaId;

  /// Copied from the manga when the row is written (see UpdateRepository), so
  /// the Updates screen and badge can filter on an index instead of following
  /// chapter -> manga links for every row. Null only on rows written before
  /// this existed, until backfillUpdateItemTypes() fills them in.
  @Index()
  @Enumerated(EnumType.name) // ordinal (byte) enums can't be nullable
  ItemType? itemType;

  String? chapterName;

  final chapter = IsarLink<Chapter>();

  String? date;

  int? updatedAt;

  Update({
    this.id = Isar.autoIncrement,
    this.clientId,
    required this.mangaId,
    required this.chapterName,
    required this.date,
    this.updatedAt = 0,
    this.itemType,
  });

  Update.fromJson(Map<String, dynamic> json) {
    clientId = json['clientId'];
    id = json['id'];
    mangaId = json['mangaId'];
    chapterName = json['chapterName'];
    date = json['date'];
    updatedAt = json['updatedAt'];
    final type = json['itemType'];
    itemType = type is int && type >= 0 && type < ItemType.values.length
        ? ItemType.values[type]
        : null;
  }

  Map<String, dynamic> toJson() => {
    'clientId': clientId,
    'id': id,
    'mangaId': mangaId,
    'chapterName': chapterName,
    'date': date,
    'updatedAt': updatedAt ?? 0,
    if (itemType != null) 'itemType': itemType!.index,
  };
}
