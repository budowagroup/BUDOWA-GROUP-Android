import 'package:flutter/material.dart';
import 'sheet_record_editor.dart' show displayRecordDate, parseRecordDate;

enum WorkHoursSort { date, worker, project }

extension WorkHoursSortLabel on WorkHoursSort {
  String get label => switch (this) {
    WorkHoursSort.date => 'За датою',
    WorkHoursSort.worker => 'За працівником',
    WorkHoursSort.project => 'За об’єктом',
  };
  IconData get icon => switch (this) {
    WorkHoursSort.date => Icons.calendar_today,
    WorkHoursSort.worker => Icons.person_outline,
    WorkHoursSort.project => Icons.location_on_outlined,
  };
  String get missingLabel => switch (this) {
    WorkHoursSort.date => 'Без дати',
    WorkHoursSort.worker => 'Без працівника',
    WorkHoursSort.project => 'Без об’єкта',
  };
}

class WorkHoursGroup {
  final String label;
  final List<List<String>> records;
  const WorkHoursGroup(this.label, this.records);
}

String _cell(List<String> row, int column) =>
    column < row.length ? row[column].trim() : '';

int compareSortNames(String a, String b) {
  const alphabet = 'aąbcćdeęfghijklłmnńoópqrsśtuvwxyzźżабвгґдеєжзиіїйклмнопрстуфхцчшщьюя';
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

/// Sort the view only. Group contents retain the original row objects so the
/// physical spreadsheet-row mapping used by UPDATE never changes.
List<WorkHoursGroup> groupWorkHours(List<List<String>> rows, WorkHoursSort mode, {String? selectedKey}) {
  final grouped = <String, List<List<String>>>{};
  final sourceOrder = Map<List<String>, int>.identity();
  for (var i = 0; i < rows.length; i++) {
    sourceOrder[rows[i]] = i;
  }
  for (final row in rows.reversed) {
    if (!row.any((v) => v.trim().isNotEmpty)) continue;
    final key = switch (mode) {
      WorkHoursSort.date => displayRecordDate(_cell(row, 0)),
      WorkHoursSort.worker => _cell(row, 1),
      WorkHoursSort.project => _cell(row, 2),
    };
    grouped.putIfAbsent(key, () => <List<String>>[]).add(row);
  }
  for (final records in grouped.values) {
    records.sort((a, b) {
      if (mode != WorkHoursSort.date) {
        final byDate = _compareDates(_cell(a, 0), _cell(b, 0));
        if (byDate != 0) return byDate;
      }
      if (mode != WorkHoursSort.worker) {
        final byName = compareSortNames(_cell(a, 1), _cell(b, 1));
        if (byName != 0) return byName;
      }
      final byStart = _cell(a, 3).compareTo(_cell(b, 3));
      if (byStart != 0) return byStart;
      return sourceOrder[b]!.compareTo(sourceOrder[a]!);
    });
  }
  final keys = grouped.keys.toList()..sort((a, b) {
    if (a.isEmpty != b.isEmpty) return a.isEmpty ? 1 : -1;
    return mode == WorkHoursSort.date ? _compareDates(a, b) : compareSortNames(a, b);
  });
  return [
    for (final key in keys)
      WorkHoursGroup(key.isEmpty ? mode.missingLabel : key, grouped[key]!)
  ];
}

class WorkHoursSortSelector extends StatelessWidget {
  final WorkHoursSort value;
  final ValueChanged<WorkHoursSort>? onChanged;
  const WorkHoursSortSelector({super.key, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<WorkHoursSort>(
    initialValue: value,
    isExpanded: true,
    decoration: const InputDecoration(
      labelText: 'Сортування',
      border: OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white,
      isDense: true,
    ),
    items: WorkHoursSort.values.map((mode) => DropdownMenuItem(
      value: mode,
      child: Text(mode.label),
    )).toList(),
    onChanged: onChanged == null ? null : (mode) {
      if (mode != null) onChanged!(mode);
    },
  );
}

/// Flatten headers and records, so large worker/project groups remain lazy.
class WorkHoursGroupedList extends StatelessWidget {
  final List<List<String>> rows;
  final WorkHoursSort mode;
  final Widget Function(List<String>, int) recordBuilder;
  const WorkHoursGroupedList({super.key, required this.rows, required this.mode,
    required this.recordBuilder});

  @override
  Widget build(BuildContext context) {
    final entries = <Object>[
      for (final group in groupWorkHours(rows, mode)) ...[group, ...group.records]
    ];
    return ListView.builder(
      key: ValueKey('work-hours-${mode.name}'),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final item = entries[index];
        if (item is WorkHoursGroup) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
            child: Row(children: [
              Icon(mode.icon, size: 17, color: const Color(0xFF17365B)),
              const SizedBox(width: 7),
              Expanded(child: Text(item.label, style: const TextStyle(
                fontSize: 17, fontWeight: FontWeight.bold,
                color: Color(0xFF17365B)))),
              Text('${item.records.length} записів'),
            ]),
          );
        }
        return recordBuilder(item as List<String>, index);
      },
    );
  }
}
