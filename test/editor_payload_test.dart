import 'package:flutter_test/flutter_test.dart';
import 'package:budowa_group/sheet_record_editor.dart';

void main() {
  test('work-hours start is mandatory and end is optional', () {
    final fields = testFields('hours', 'Робочі години');
    expect(fields.singleWhere((f) => f.column == 3).required, isTrue);
    expect(fields.singleWhere((f) => f.column == 4).required, isFalse);
    expect(fields.singleWhere((f) => f.column == 5).required, isFalse);
    expect(fields.indexWhere((f) => f.column == 5),
        lessThan(fields.indexWhere((f) => f.column == 4)));
  });

  test('Polish and American amounts normalize without accepting garbage', () {
    expect(testNumber('5,089.00'), '5089.00');
    expect(testNumber('84\u00a0603,50 zł'), '84603.50');
    expect(testNumber('101,94'), '101.94');
    expect(double.tryParse(testNumber('abc123')), isNull);
    expect(double.tryParse(testNumber('12 34')), isNull);
    expect(displayZloty('5,089.00'), '5 089,00 zł');
    expect(displayZloty('101.94'), '101,94 zł');
    expect(displayZloty('-1234.5'), '-1 234,50 zł');
    expect(displayZloty('#REF!'), '#REF!');
  });

  test('historical dropdown retains only its own original reference', () {
    final options = retainOriginalReferences('hours', 'Робочі години',
      {1: ['Active'], 2: ['Current'], 10: ['ЛИСТОПАД 2026']},
      ['29.11.2026', 'Archived worker', 'Archived project', '08:00', '16:00',
        '', '', '', '', '', 'Old month']);
    expect(options[1], ['Active', 'Archived worker']);
    expect(options[2], ['Current', 'Archived project']);
    expect(options[10], ['ЛИСТОПАД 2026']);
  });

  test('expected values use the actual editable column numbers', () {
    final fields = testFields('finance', 'Операції');
    final source = <String>[
      '', '21.11.2026', 'Ігор', '1,588.00', 'Витрати',
      'Повний опис', 'Матеріали', 'Rembertow Rafal', 'FV/2026/1'
    ];

    final expected = expectedEditableFields(fields, source);
    expect(expected.keys.toSet(), equals({'1','2','3','4','5','6','7','8'}));
    expect(expected['1'], '21.11.2026');
    expect(expected['3'], '1,588.00');
    expect(expected['8'], 'FV/2026/1');
    expect(expected.containsKey('undefined'), isFalse);
  });

  test('work hours expected values skip computed columns', () {
    final source = <String>[
      '20.11.2026', 'Тестовий працівник', 'Rembertow Rafal', '07:00',
      '17:00', '0,50', '9,50', '35,00 zł', '332,50 zł',
      '10,00 zł', 'ЛИСТОПАД 2026', '0,00 zł', '', '322,50 zł', '',
    ];
    final expected = expectedEditableFields(
        testFields('hours', 'Робочі години'), source);
    expect(expected.keys.toSet(), equals(
        {'0','1','2','3','4','5','9','10','11','12','14'}));
    expect(expected['5'], '0,50');
    expect(expected['9'], '10,00 zł');
    expect(expected.containsKey('6'), isFalse);
    expect(expected.containsKey('7'), isFalse);
    expect(expected.containsKey('8'), isFalse);
    expect(expected.containsKey('13'), isFalse);
  });

  test('verbatim values are preserved to detect concurrent updates', () {
    final fields = testFields('hours', 'Працівники');
    final expected = expectedEditableFields(
      fields, ['Тест', 'Майстер  ', '40,00 zł', 'Так', ''] );
    expect(expected['1'], 'Майстер  ');
    expect(expected['0'], 'Тест');
  });

  test('sorting does not lose the physical source spreadsheet row', () {
    final older = <String>['01.11.2026', 'Ігор'];
    final newer = <String>['21.11.2026', 'Роман'];
    final source = <List<String>>[older, newer];
    final physicalRows = <int>[17, 275];
    final newestFirst = source.reversed.toList();
    expect(sourceSheetRowForRecord(source, physicalRows, newestFirst.first), 275);
    expect(sourceSheetRowForRecord(source, physicalRows, newestFirst.last), 17);
  });

  test('non-source records cannot be edited', () {
    final source = <List<String>>[
      ['21.11.2026', 'Ігор'],
    ];
    expect(sourceSheetRowForRecord(source, [42], ['21.11.2026', 'Ігор']), isNull);
    expect(sourceSheetRowForRecord(source, [], source.first), isNull);
  });
}
