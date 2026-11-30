import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budowa_group/sheet_record_editor.dart';

void main() {
  const dateField = TestField(0, 'Дата', kind: 'date', required: true);
  test('existing sheet and ISO dates open in day.month.year format', () {
    expect(testInitial(dateField, '01.11.2026'), '01.11.2026');
    expect(testInitial(dateField, '2026-11-01'), '01.11.2026');
    expect(testInitial(dateField, '1.2.2027'), '01.02.2027');
  });

  testWidgets('editing displays dates with dots and sends canonical ISO to API',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, String>? saved;
    await tester.pumpWidget(MaterialApp(home: SheetRecordEditor(
      book: 'finance', tab: 'Операції', sheetRow: 4,
      original: const ['', '2026-11-01', 'TEST', '12,00 zł',
        'Витрати', 'TEST', '', '', ''],
      onSave: (values, _) async { saved = values; },
    )));
    final date = find.byType(TextFormField).first;
    expect(tester.widget<TextFormField>(date).controller!.text, '01.11.2026');
    await tester.enterText(date, '31.02.2027');
    await tester.tap(find.text('Зберегти зміни'));
    await tester.pumpAndSettle();
    expect(find.text('Редагувати запис в оригінальній таблиці?'), findsNothing);
    expect(saved, isNull);
    await tester.enterText(date, '09.02.2027');
    await tester.tap(find.text('Зберегти зміни'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Підтвердити'));
    await tester.pumpAndSettle();
    expect(saved?['1'], '2027-02-09');
  });

  testWidgets('calendar selection puts day.month.year into a new record',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: SheetRecordEditor(
      book: 'finance', tab: 'Операції', onSave: (_, __) async {},
    )));
    final date = find.byType(TextFormField).first;
    await tester.enterText(date, '05.11.2026');
    await tester.tap(find.byIcon(Icons.calendar_month));
    await tester.pumpAndSettle();
    await tester.tap(find.text('8').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(date).controller!.text, '08.11.2026');
  });
}
