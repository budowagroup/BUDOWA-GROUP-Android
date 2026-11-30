import 'sheet_record_editor.dart' show parseRecordDate;

enum OperationsSort { date, buyer, category, project }

class OperationsGroup {
  final String label;
  final List<List<String>> records;
  const OperationsGroup(this.label, this.records);
}

String _cell(List<String> row, int column) =>
    column < row.length ? row[column].trim() : '';

/// Baseline: preserve the existing operations list's newest-first order.
List<OperationsGroup> groupOperations(List<List<String>> source, OperationsSort mode) {
  final indexed = source.asMap().entries.where((entry) =>
    entry.value.any((value) => value.trim().isNotEmpty)).toList();
  indexed.sort((a, b) {
    final da = parseRecordDate(_cell(a.value, 1));
    final db = parseRecordDate(_cell(b.value, 1));
    if (da != null && db != null) {
      final diff = db.compareTo(da);
      if (diff != 0) return diff;
    } else if (da != null) { return -1; }
    else if (db != null) { return 1; }
    return b.key.compareTo(a.key);
  });
  return [OperationsGroup('', indexed.map((entry) => entry.value).toList())];
}
