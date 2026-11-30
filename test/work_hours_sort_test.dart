import 'package:budowa_group/sheet_record_editor.dart';
import 'package:budowa_group/work_hours_sort.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final a = <String>['10.11.2026', 'Ярослав', 'Rembertów', '10:00'];
  final b = <String>['2026-11-11', 'Ігор', 'Łomianki', '08:00'];
  final c = <String>['11.11.2026', 'Андрій', 'Rembertów', '06:00'];
  final d = <String>['11.11.2026', 'Ігор', 'Łomianki', '06:00'];
  final e = <String>['09.11.2026', 'Ярослав', 'Łomianki', '07:00'];
  final missing = <String>['', '', '', '11:00'];
  final empty = <String>['', '', '', ''];
  final source = [a, b, c, d, e, missing, empty];

  test('date grouping is newest first with same-date names and start times sorted', () {
    final groups = groupWorkHours(source, WorkHoursSort.date);
    expect(groups.map((g) => g.label), [
      '11.11.2026', '10.11.2026', '09.11.2026', 'Без дати']);
    expect(groups.first.records, [c, d, b]);
  });

  test('worker grouping is alphabetical with newest dates inside each worker', () {
    final groups = groupWorkHours(source, WorkHoursSort.worker);
    expect(groups.map((g) => g.label), ['Андрій', 'Ігор', 'Ярослав', 'Без працівника']);
    expect(groups[1].records, [d, b]);
    expect(groups[2].records, [a, e]);
  });

  test('project grouping respects Polish alphabet and chronological records', () {
    final groups = groupWorkHours(source, WorkHoursSort.project);
    expect(groups.map((g) => g.label), ['Łomianki', 'Rembertów', 'Без об’єкта']);
    expect(groups[0].records, [d, b, e]);
    expect(groups[1].records, [c, a]);
  });

  test('every sort keeps the original record references and spreadsheet row numbers', () {
    for (final mode in WorkHoursSort.values) {
      final groups = groupWorkHours(source, mode);
      final records = groups.expand((g) => g.records).toList();
      expect(records.length, 6);
      for (final record in records) {
        expect(source.any((original) => identical(original, record)), isTrue);
      }
      expect(sourceSheetRowForRecord(source, [4, 7, 12, 20, 23, 24, 25], d), 20);
      expect(source, [a, b, c, d, e, missing, empty]);
    }
  });

  testWidgets('dropdown changes the visible grouping without losing records', (tester) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var selected = WorkHoursSort.date;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(builder: (context, setState) => Column(
          children: [
            WorkHoursSortSelector(value: selected,
              onChanged: (mode) => setState(() => selected = mode)),
            Expanded(child: WorkHoursGroupedList(
              rows: source, mode: selected,
              recordBuilder: (row, index) => Text('record: ${row.join("|")}'),
            )),
          ],
        )),
      ),
    ));
    final dropdown = find.byType(DropdownButtonFormField<WorkHoursSort>);
    expect(find.text('11.11.2026'), findsOneWidget);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('За працівником').last);
    await tester.pumpAndSettle();
    expect(selected, WorkHoursSort.worker);
    expect(find.text('Андрій'), findsOneWidget);
    expect(find.text('11.11.2026'), findsNothing);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('За об’єктом').last);
    await tester.pumpAndSettle();
    expect(selected, WorkHoursSort.project);
    expect(find.text('Łomianki'), findsOneWidget);
    for (final row in [a, b, c, d, e, missing]) {
      expect(find.text('record: ${row.join("|")}'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
