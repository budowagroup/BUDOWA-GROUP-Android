import 'package:budowa_group/operations_sort.dart';
import 'package:budowa_group/sheet_record_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final a = <String>['', '25.11.2026', 'Ярослав', '400,00', 'Витрати', 'Паливо', 'Паливо', 'Rembertów', ''];
  final b = <String>['', '2026-11-25', 'Ігор', '99,00', 'Витрати', 'Абонемент', 'Адміністрування', 'Łomianki', ''];
  final c = <String>['', '24.11.2026', 'Ярослав', '200,00', 'Надходження', 'Повернення', 'Інше', 'Łomianki', ''];
  final d = <String>['', '26.11.2026', 'Ігор', '120,00', 'Витрати', 'Матеріали', 'Паливо', 'Rembertów', ''];
  final e = <String>['', '25.11.2026', 'Андрій', '30,00', 'Витрати', 'Послуги', 'Послуги', 'Łomianki', ''];
  final missing = <String>['', '23.11.2026', '', '10,00', 'Витрати', 'Старий запис', '', '', ''];
  final empty = List<String>.filled(9, '');
  final source = [a, b, c, d, e, missing, empty];

  test('date mode preserves the existing flat newest-first list and tie order', () {
    final groups = groupOperations(source, OperationsSort.date);
    expect(groups.length, 1);
    expect(groups.single.label, '');
    expect(groups.single.records, [d, e, b, a, c, missing]);
  });

  test('buyers are grouped alphabetically with newest operations first', () {
    final groups = groupOperations(source, OperationsSort.buyer);
    expect(groups.map((g) => g.label), ['Андрій', 'Ігор', 'Ярослав', 'Без закупівельника']);
    expect(groups[1].records, [d, b]);
    expect(groups[2].records, [a, c]);
  });

  test('categories are grouped alphabetically with Other last and missing retained', () {
    final groups = groupOperations(source, OperationsSort.category);
    expect(groups.map((g) => g.label), ['Адміністрування', 'Паливо', 'Послуги', 'Інше', 'Без категорії']);
    expect(groups[1].records, [d, a]);
    expect(groups[3].records, [c]);
  });

  test('projects are grouped in Polish alphabet order and keep date ordering', () {
    final groups = groupOperations(source, OperationsSort.project);
    expect(groups.map((g) => g.label), ['Łomianki', 'Rembertów', 'Без об’єкта']);
    expect(groups[0].records, [e, b, c]);
    expect(groups[1].records, [d, a]);
  });

  test('all modes retain every nonempty original row and its edit mapping', () {
    for (final mode in OperationsSort.values) {
      final records = groupOperations(source, mode).expand((g) => g.records).toList();
      expect(records.length, 6);
      for (final row in [a, b, c, d, e, missing]) {
        expect(records.where((record) => identical(record, row)).length, 1);
      }
      expect(sourceSheetRowForRecord(source, [4, 8, 12, 17, 20, 25, 30], records.firstWhere((row) => identical(row, d))), 17);
      expect(source, [a, b, c, d, e, missing, empty]);
    }
  });

  testWidgets('finance selector changes visible groups and edits the original row', (tester) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var selected = OperationsSort.date;
    int? editRow;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(builder: (context, setState) => Column(
          children: [
            OperationsSortSelector(value: selected,
              onChanged: (mode) => setState(() => selected = mode)),
            Expanded(child: OperationsGroupedList(
              rows: source, mode: selected,
              recordBuilder: (row, _) => TextButton(
                onPressed: () => editRow = sourceSheetRowForRecord(
                  source, [4, 8, 12, 17, 20, 25, 30], row),
                child: Text('record: ${row[5]}'),
              ),
            )),
          ],
        )),
      ),
    ));
    final dropdown = find.byType(DropdownButtonFormField<OperationsSort>);
    Future<void> select(String text) async {
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }
    await select('За закупівельником');
    expect(selected, OperationsSort.buyer);
    expect(find.text('Андрій'), findsOneWidget);
    await select('За категорією');
    expect(selected, OperationsSort.category);
    expect(find.text('Паливо'), findsOneWidget);
    expect(find.text('Андрій'), findsNothing);
    await select('За об’єктом');
    expect(selected, OperationsSort.project);
    expect(find.text('Łomianki'), findsOneWidget);
    for (final row in [a, b, c, d, e, missing]) {
      expect(find.text('record: ${row[5]}'), findsOneWidget);
    }
    await tester.tap(find.text('record: Матеріали'));
    expect(editRow, 17);
    await select('За датою');
    expect(selected, OperationsSort.date);
    expect(find.text('Łomianki'), findsNothing);
    expect(tester.getTopLeft(find.text('record: Матеріали')).dy,
      lessThan(tester.getTopLeft(find.text('record: Послуги')).dy));
    expect(tester.takeException(), isNull);
  });
}
