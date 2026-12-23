import 'package:drift/drift.dart';

/// Categories scoped separately to either `'habit'` or `'task'`.
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60)();

  /// Either `'habit'` or `'task'`.
  TextColumn get scope => text().withLength(min: 1, max: 16)();

  TextColumn get colorHex => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {name, scope},
  ];
}
