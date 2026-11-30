import 'package:budowa_group/work_hours_sort.dart';
import 'package:budowa_group/sheet_record_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final a = <String>['10.11.2026','Artur Pielacha','Rembertów','10:00'];
  final b = <String>['2026-11-11','Ігор','Łomianki','08:00'];
  final c = <String>['11.11.2026','Artur Pielacha','Rembertów','06:00'];
  final d = <String>['11.11.2026','Ігор','Łomianki','06:00'];
  final e = <String>['09.11.2026','Ярослав','Łomianki','07:00'];
  final missing = <String>['','','','11:00'];
  final empty = <String>['','','',''];
  final source = [a,b,c,d,e,missing,empty];

  test('choosing one worker exposes only that worker, newest first', () {
    final groups = groupWorkHours(source, WorkHoursSort.worker, selectedKey: 'Artur Pielacha');
    expect(groups.map((g) => g.label), ['Artur Pielacha']);
    expect(groups.single.records, [c,a]);
  });

  test('one date matches both original display and ISO formats', () {
    final groups = groupWorkHours(source, WorkHoursSort.date, selectedKey: '11.11.2026');
    expect(groups.map((g) => g.label), ['11.11.2026']);
    expect(groups.single.records, [c,d,b]);
  });

  test('one project preserves dates and original physical edit row', () {
    final groups = groupWorkHours(source, WorkHoursSort.project, selectedKey: 'Łomianki');
    expect(groups.map((g) => g.label), ['Łomianki']);
    expect(groups.single.records, [d,b,e]);
    final target = groups.single.records.first;
    expect(identical(target,d), isTrue);
    expect(sourceSheetRowForRecord(source,[4,8,9,17,20,21,22],target),17);
    expect(source, [a,b,c,d,e,missing,empty]);
  });

  test('a missing field is selectable without confusing it with all', () {
    final groups = groupWorkHours(source, WorkHoursSort.worker, selectedKey: '');
    expect(groups.map((g) => g.label), ['Без працівника']);
    expect(groups.single.records,[missing]);
  });

  test('all or a stale choice retains every nonempty row after refresh', () {
    for (final key in <String?>[null,'removed worker']) {
      final records = groupWorkHours(source, WorkHoursSort.worker, selectedKey: key)
        .expand((g) => g.records).toList();
      expect(records.length,6);
      for (final row in [a,b,c,d,e,missing]) {
        expect(records.where((r) => identical(r,row)).length,1);
      }
    }
  });

  test('available choices are deduplicated and ordered as the groups', () {
    expect(workHoursFilterKeys(source, WorkHoursSort.date),
      ['11.11.2026','10.11.2026','09.11.2026','']);
    expect(workHoursFilterKeys(source, WorkHoursSort.worker),
      ['Artur Pielacha','Ігор','Ярослав','']);
    expect(workHoursFilterKeys(source, WorkHoursSort.project),
      ['Łomianki','Rembertów','']);
    expect(workHoursFilterKeys([empty], WorkHoursSort.worker), isEmpty);
  });

  testWidgets('second dropdown changes choices with mode and filters actual cards', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var mode = WorkHoursSort.date;
    String? selected;
    int? editRow;
    String recordText(List<String> row) => 'record: ${row.join("|")}';
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: StatefulBuilder(builder: (context, setState) => Column(children: [
        WorkHoursSortSelector(value: mode, onChanged: (next) => setState(() {
          mode = next; selected = null;
        })),
        WorkHoursFilterSelector(rows: source, mode: mode, selectedKey: selected,
          onChanged: (key) => setState(() => selected = key)),
        Expanded(child: WorkHoursGroupedList(rows: source, mode: mode,
          selectedKey: selected, recordBuilder: (row, _) => TextButton(
            onPressed: () => editRow = sourceSheetRowForRecord(
              source,[4,8,9,17,20,21,22],row),
            child: Text(recordText(row)),
          ),
        )),
      ])),
    )));
    final sorting = find.byType(DropdownButtonFormField<WorkHoursSort>);
    final filter = find.byType(DropdownButtonFormField<String>);
    Future<void> select(Finder menu, String label) async {
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }
    expect(find.text('Усі дати'), findsOneWidget);
    await select(filter, '11.11.2026');
    expect(selected, '11.11.2026');
    expect(find.text(recordText(c)), findsOneWidget);
    expect(find.text(recordText(b)), findsOneWidget);
    expect(find.text(recordText(a)), findsNothing);
    await select(sorting, 'За працівником');
    expect(selected, isNull);
    expect(find.text('Усі працівники'), findsOneWidget);
    await select(filter, 'Artur Pielacha');
    expect(selected, 'Artur Pielacha');
    expect(find.text(recordText(c)), findsOneWidget);
    expect(find.text(recordText(a)), findsOneWidget);
    expect(find.text(recordText(b)), findsNothing);
    await select(sorting, 'За об’єктом');
    expect(selected, isNull);
    expect(find.text('Усі об’єкти'), findsOneWidget);
    await select(filter, 'Łomianki');
    expect(selected, 'Łomianki');
    expect(find.text(recordText(d)), findsOneWidget);
    expect(find.text(recordText(e)), findsOneWidget);
    expect(find.text(recordText(a)), findsNothing);
    await tester.tap(find.text(recordText(d)));
    expect(editRow,17);
    await select(filter, 'Усі об’єкти');
    expect(selected, isNull);
    expect(find.text(recordText(a)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
