import 'package:budowa_group/operations_sort.dart';
import 'package:budowa_group/sheet_record_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final a = <String>['','25.11.2026','Ярослав','400,00','Витрати','Паливо','Паливо','Rembertów',''];
  final b = <String>['','2026-11-25','Ігор','99,00','Витрати','Абонемент','Адміністрування','Łomianki',''];
  final c = <String>['','24.11.2026','Ярослав','200,00','Надходження','Повернення','Інше','Łomianki',''];
  final d = <String>['','26.11.2026','Ігор','120,00','Витрати','Матеріали','Паливо','Rembertów',''];
  final e = <String>['','25.11.2026','Андрій','30,00','Витрати','Послуги','Послуги','Łomianki',''];
  final missing = <String>['','23.11.2026','','10,00','Витрати','Старий запис','','',''];
  final empty = List<String>.filled(9, '');
  final source = [a,b,c,d,e,missing,empty];

  test('selected buyer exposes only their own operations newest first', () {
    final groups = groupOperations(source, OperationsSort.buyer, selectedKey: 'Ярослав');
    expect(groups.map((g) => g.label), ['Ярослав']);
    expect(groups.single.records,[a,c]);
  });
  test('category filter exposes only operations in the selected category', () {
    final groups = groupOperations(source, OperationsSort.category, selectedKey: 'Паливо');
    expect(groups.map((g) => g.label), ['Паливо']);
    expect(groups.single.records,[d,a]);
  });
  test('project filter retains chronology and the original physical edit row', () {
    final groups = groupOperations(source, OperationsSort.project, selectedKey: 'Łomianki');
    expect(groups.map((g) => g.label), ['Łomianki']);
    expect(groups.single.records,[e,b,c]);
    final row = groups.single.records[1];
    expect(identical(row,b),isTrue);
    expect(sourceSheetRowForRecord(source,[4,8,12,17,20,25,30],row),8);
    expect(source,[a,b,c,d,e,missing,empty]);
  });
  test('missing fields can be selected separately from all', () {
    for (final mode in [OperationsSort.buyer, OperationsSort.category, OperationsSort.project]) {
      final groups = groupOperations(source, mode, selectedKey: '');
      expect(groups.single.records,[missing]);
    }
  });
  test('all and stale selections retain all records without duplicates', () {
    for (final mode in OperationsSort.values) {
      for (final key in <String?>[null,'removed value']) {
        final records = groupOperations(source, mode, selectedKey: key)
          .expand((g) => g.records).toList();
        expect(records.length,6);
        for (final row in [a,b,c,d,e,missing]) {
          expect(records.where((r) => identical(r,row)).length,1);
        }
      }
    }
  });
  test('date mode remains the flat chronological list even with a stale filter', () {
    final groups = groupOperations(source, OperationsSort.date, selectedKey: 'Ярослав');
    expect(groups.single.label,'');
    expect(groups.single.records,[d,e,b,a,c,missing]);
  });

  test('filter choices are unique, ordered and retain missing and historical values', () {
    expect(operationsFilterKeys(source, OperationsSort.buyer),
      ['Андрій','Ігор','Ярослав','']);
    expect(operationsFilterKeys(source, OperationsSort.category),
      ['Адміністрування','Паливо','Послуги','Інше','']);
    expect(operationsFilterKeys(source, OperationsSort.project),
      ['Łomianki','Rembertów','']);
    expect(operationsFilterKeys(source, OperationsSort.date),isEmpty);
    expect(operationsFilterKeys([empty], OperationsSort.buyer),isEmpty);
  });

  testWidgets('dependent finance selector filters cards and preserves their edit mapping', (tester) async {
    tester.view.physicalSize = const Size(400,800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var mode = OperationsSort.date;
    String? selected;
    int? editRow;
    String recordText(List<String> row) => 'record: ${row[5]}';
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: StatefulBuilder(builder: (context, setState) => Column(children: [
        OperationsSortSelector(value: mode, onChanged: (next) => setState(() {
          mode = next; selected = null;
        })),
        if (mode.supportsFilter)
          OperationsFilterSelector(rows: source, mode: mode, selectedKey: selected,
            onChanged: (key) => setState(() => selected = key)),
        Expanded(child: OperationsGroupedList(rows: source, mode: mode,
          selectedKey: selected, recordBuilder: (row, _) => TextButton(
            onPressed: () => editRow = sourceSheetRowForRecord(
              source,[4,8,12,17,20,25,30],row),
            child: Text(recordText(row)),
          ),
        )),
      ])),
    )));
    final sorting = find.byType(DropdownButtonFormField<OperationsSort>);
    final filter = find.byType(DropdownButtonFormField<String>);
    Future<void> select(Finder menu, String label) async {
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }
    expect(filter, findsNothing);
    await select(sorting, 'За закупівельником');
    expect(find.text('Усі закупівельники'),findsOneWidget);
    await select(filter,'Ярослав');
    expect(selected,'Ярослав');
    expect(find.text(recordText(a)),findsOneWidget);
    expect(find.text(recordText(c)),findsOneWidget);
    expect(find.text(recordText(b)),findsNothing);
    await select(sorting,'За категорією');
    expect(selected,isNull);
    expect(find.text('Усі категорії'),findsOneWidget);
    await select(filter,'Паливо');
    expect(selected,'Паливо');
    expect(find.text(recordText(d)),findsOneWidget);
    expect(find.text(recordText(a)),findsOneWidget);
    expect(find.text(recordText(e)),findsNothing);
    await select(sorting,'За об’єктом');
    expect(selected,isNull);
    expect(find.text('Усі об’єкти'), findsOneWidget);
    await select(filter,'Łomianki');
    expect(selected,'Łomianki');
    expect(find.text(recordText(b)),findsOneWidget);
    expect(find.text(recordText(c)),findsOneWidget);
    expect(find.text(recordText(a)),findsNothing);
    await tester.tap(find.text(recordText(b)));
    expect(editRow,8);
    await select(filter,'Усі об’єкти');
    expect(selected,isNull);
    expect(find.text(recordText(a)),findsOneWidget);
    await select(sorting,'За датою');
    expect(filter,findsNothing);
    expect(find.text(recordText(a)),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
}
