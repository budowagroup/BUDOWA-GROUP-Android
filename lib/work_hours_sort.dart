import 'sheet_record_editor.dart' show displayRecordDate, parseRecordDate;

enum WorkHoursSort { date, worker, project }

class WorkHoursGroup {
  final String label;
  final List<List<String>> records;
  const WorkHoursGroup(this.label, this.records);
}

String _cell(List<String> row, int column) =>
    column < row.length ? row[column].trim() : '';

int _compareNames(String a, String b) {
  const alphabet = 'abcdefghijklmnopqrstuvwxyzабвгґдеєжзиіїйклмнопрстуфхцчшщьюя';
  final left = a.trim().toLowerCase().runes.toList();
  final right = b.trim().toLowerCase().runes.toList();
  int rank(int c) {
    final i = alphabet.indexOf(String.fromCharCode(c));
    return i >= 0 ? i : 1000 + c;
  }
  for (var i = 0; i < left.length && i < right.length; i++) {
    final diff = rank(left[i]).compareTo(rank(right[i]));
    if (diff != 0) return diff;
  }
  return left.length.compareTo(right.length);
}

int _compareDates(String a, String b) {
  final da = parseRecordDate(a), db = parseRecordDate(b);
  if (da != null && db != null) return db.compareTo(da);
  if (da != null) return -1;
  if (db != null) return 1;
  return a.compareTo(b);
}

// Baseline: preserve existing date grouping for regression comparisons.
List<WorkHoursGroup> groupWorkHours(List<List<String>> rows, WorkHoursSort mode) {
  final grouped = <String, List<List<String>>>{};
  for (final row in rows.reversed) {
    if (!row.any((v) => v.trim().isNotEmpty)) continue;
    final date = _cell(row, 0).isEmpty ? 'Без дати' : displayRecordDate(_cell(row, 0));
    grouped.putIfAbsent(date, () => <List<String>>[]).add(row);
  }
  for (final records in grouped.values) {
    records.sort((a, b) {
      final byName = _compareNames(_cell(a, 1), _cell(b, 1));
      if (byName != 0) return byName;
      return _cell(a, 3).compareTo(_cell(b, 3));
    });
  }
  final keys = grouped.keys.toList()..sort(_compareDates);
  return [for (final key in keys) WorkHoursGroup(key, grouped[key]!)];
}
