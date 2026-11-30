import 'package:budowa_group/audit_history_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('owner history shows actor, action, time and changed values',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: AuditHistoryScreen(
      loadPage: (book, beforeRow) async => {
        'events': [
          {
            'action': 'update', 'target': 'hours:Робочі години',
            'actor': 'admin@example.test', 'role': 'admin',
            'time': '2026-11-29T14:00:00Z', 'rowNumber': 425,
            'status': 'DONE', 'hasDetails': true,
            'changes': [
              {'field': 'Перерва', 'before': '0.5', 'after': '1'}
            ],
          }
        ],
        'nextBeforeRow': null,
      },
    )));
    await tester.pumpAndSettle();
    expect(find.text('Редагування • Робочі години'), findsOneWidget);
    expect(find.text('Хто: admin@example.test (Адміністратор)'), findsOneWidget);
    expect(find.text('Перерва: 0.5 → 1'), findsOneWidget);
    expect(find.textContaining('29.11.2026'), findsOneWidget);
    expect(find.textContaining('425'), findsOneWidget);
  });

  testWidgets('history can switch books and load previous pages',
      (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(MaterialApp(home: AuditHistoryScreen(
      loadPage: (book, beforeRow) async {
        calls.add('$book:$beforeRow');
        return {
          'events': <Map<String, dynamic>>[],
          'nextBeforeRow': beforeRow == null ? 20 : null,
        };
      },
    )));
    await tester.pumpAndSettle();
    // A page with older records uses the provided cursor.
    await tester.tap(find.text('Фінанси'));
    await tester.pumpAndSettle();
    expect(calls, ['hours:null', 'finance:null']);
    await tester.tap(find.text('Показати попередні записи'));
    await tester.pumpAndSettle();
    expect(calls, ['hours:null', 'finance:null', 'finance:20']);
    expect(find.text('Історія поки порожня'), findsOneWidget);
  });
}
