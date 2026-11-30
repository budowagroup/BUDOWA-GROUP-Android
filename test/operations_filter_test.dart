import 'package:budowa_group/operations_sort.dart';
import 'package:budowa_group/sheet_record_editor.dart';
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
}
