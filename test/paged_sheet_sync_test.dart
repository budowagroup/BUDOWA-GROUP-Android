import 'package:flutter_test/flutter_test.dart';
import 'package:budowa_group/paged_sheet_sync.dart';

void main() {
  test('500-row pages keep new rows and physical row positions after gaps', () async {
    final starts = <int>[];
    final result = await readSheetPages(
      startRow: 4, pageSize: 500,
      read: (start, limit, first) async {
        starts.add(start);
        return {
          'ok': true, if (first) 'lastDataRow': 1005,
          'rows': List.generate(limit, (i) => [
            start + i == 1005 ? 'new record' : '',
          ]),
        };
      },
    );
    expect(starts, [4, 504, 1004]);
    expect(result.expand((p) => p.rows).length, 1002);
    expect(result.last.rows.last.single, 'new record');
    expect(result.last.start + result.last.rows.length - 1, 1005);
  });
  test('empty original still retains first response metadata', () async {
    final pages = await readSheetPages(startRow: 4, pageSize: 500,
      read: (_, limit, first) async => {
        'ok': true, 'lastDataRow': 3,
        'rows': List.generate(limit, (_) => ['']),
        'employeePage': {'rows': []},
      });
    expect(pages.length, 1);
    expect(pages.single.rows, isEmpty);
    expect(pages.single.response['employeePage'], isNotNull);
  });
  test('legacy API retains records without metadata and stops at short page', () async {
    final pages = await readSheetPages(startRow: 4, pageSize: 100,
      read: (start, limit, first) async => {
        'ok': true, 'rows': List.generate(start == 4 ? 100 : 2, (_) => ['old']),
      });
    expect(pages.map((p) => p.start), [4, 104]);
    expect(pages.last.rows.length, 2);
  });
  test('short page before declared final row fails, never silently truncates', () async {
    await expectLater(readSheetPages(startRow: 4, pageSize: 500,
      read: (_, __, ___) async => {'ok':true, 'lastDataRow': 800, 'rows': [['bad']]}),
      throwsFormatException);
  });
  test('overlapping refreshes are suppressed and old responses are invalidated', () {
    final sync = SheetSyncGate();
    final a = sync.begin()!;
    expect(sync.begin(), isNull);
    sync.cancel();
    final b = sync.begin()!;
    expect(sync.isCurrent(a), false);
    expect(sync.isCurrent(b), true);
    sync.finish(a);
    expect(sync.active, true);
    sync.finish(b);
    expect(sync.active, false);
  });
}
