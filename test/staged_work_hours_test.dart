import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budowa_group/sheet_record_editor.dart';

void main() {
  testWidgets('start, break and finish save independently', (tester) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final saves = <Map<String, String>>[];
    final row = <String>['30.11.2026', 'TEST worker', 'TEST object', '07:30',
      '', '', '', '', '', '', '', '', '', '', ''];
    Future<void> openEditor(int? sheetRow) async {
      await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: SheetRecordEditor(
          book: 'hours', tab: 'Робочі години', sheetRow: sheetRow,
          original: row, canWriteOpenWorkHours: true,
          onSave: (values, _) async { saves.add(values); },
        ),
      ));
      await tester.pumpAndSettle();
    }
    Finder field(String label) => find.byWidgetPredicate((widget) =>
      widget is TextField && widget.decoration?.labelText == label);
    Future<void> save(String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Підтвердити'), findsOneWidget);
      await tester.tap(find.text('Підтвердити'));
      await tester.pumpAndSettle();
    }
    await openEditor(null);
    await save('Додати у TEST-таблицю');
    expect(saves.single['3'], '07:30');
    expect(saves.single['4'], '');
    expect(saves.single['5'], '');

    await openEditor(5);
    await tester.enterText(field('Перерва (год)'), '0,5');
    await save('Зберегти зміни у TEST');
    expect(saves[1]['4'], '');
    expect(saves[1]['5'], '0.5');

    row[5] = '0,5';
    await openEditor(5);
    await tester.enterText(field('Кінець'), '16:00');
    await save('Зберегти зміни у TEST');
    expect(saves[2]['3'], '07:30');
    expect(saves[2]['4'], '16:00');
    expect(saves[2]['5'], '0.5');
  });
}
