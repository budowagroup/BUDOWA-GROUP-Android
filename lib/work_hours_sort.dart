import 'package:flutter/material.dart';
import 'sheet_record_editor.dart' show displayRecordDate, parseRecordDate;

enum WorkHoursSort { date, worker, project }

extension WorkHoursSortLabel on WorkHoursSort {
  String get label => switch (this) {
    WorkHoursSort.date => 'За датою',
    WorkHoursSort.worker => 'За працівником',
    WorkHoursSort.project => 'За об’єктом',
  };
  String get filterLabel => switch (this) {
    WorkHoursSort.date => 'Дата',
    WorkHoursSort.worker => 'Працівник',
    WorkHoursSort.project => 'Об’єкт',
  };
  String get allLabel => switch (this) {
    WorkHoursSort.date => 'Усі дати',
    WorkHoursSort.worker => 'Усі працівники',
    WorkHoursSort.project => 'Усі об’єкти',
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

String _groupKey(List<String> row, WorkHoursSort mode) => switch (mode) {
  WorkHoursSort.date => displayRecordDate(_cell(row, 0)),
  WorkHoursSort.worker => _cell(row, 1),
  WorkHoursSort.project => _cell(row, 2),
};

int _compareGroupKeys(String a, String b, WorkHoursSort mode, [Map<String,bool> employeeActive=const {}]) {
  if (a.isEmpty != b.isEmpty) return a.isEmpty ? 1 : -1;
  if(mode==WorkHoursSort.worker) {
    final activeA=employeeActive[a]!=false, activeB=employeeActive[b]!=false;
    if(activeA!=activeB) return activeA?-1:1;
  }
  return mode == WorkHoursSort.date ? _compareDates(a, b) : compareSortNames(a, b);
}

/// Only distinct values that occur in actual nonempty work-hours records.
List<String> workHoursFilterKeys(List<List<String>> rows, WorkHoursSort mode, {Map<String,bool> employeeActive=const {}}) {
  final keys = <String>{
    for (final row in rows)
      if (row.any((v) => v.trim().isNotEmpty)) _groupKey(row, mode),
  }.toList();
  keys.sort((a, b) => _compareGroupKeys(a, b, mode,employeeActive));
  return keys;
}

/// Sort the view only. Group contents retain the original row objects so the
/// physical spreadsheet-row mapping used by UPDATE never changes.
List<WorkHoursGroup> groupWorkHours(List<List<String>> rows, WorkHoursSort mode, {String? selectedKey,Map<String,bool> employeeActive=const {}}) {
  final grouped = <String, List<List<String>>>{};
  final sourceOrder = Map<List<String>, int>.identity();
  for (var i = 0; i < rows.length; i++) {
    sourceOrder[rows[i]] = i;
  }
  for (final row in rows.reversed) {
    if (!row.any((v) => v.trim().isNotEmpty)) continue;
    final key = _groupKey(row, mode);
    grouped.putIfAbsent(key, () => <List<String>>[]).add(row);
  }
  // Null means all; a missing field has an empty-string key. If refresh
  // removes the selected value, fall back to all instead of hiding records.
  final keys = selectedKey != null && grouped.containsKey(selectedKey)
      ? <String>[selectedKey]
      : (grouped.keys.toList()..sort((a, b) => _compareGroupKeys(a, b, mode,employeeActive)));
  for (final key in keys) {
    final records = grouped[key]!;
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

/// The second dropdown shares the grouping keys, so each displayed choice
/// selects exactly the related records (including historical/missing values).
class WorkHoursFilterSelector extends StatelessWidget {
  final List<List<String>> rows;
  final WorkHoursSort mode;
  final String? selectedKey;
  final ValueChanged<String?>? onChanged;
  final Map<String,bool> employeeActive;
  final Color Function(String)? choiceColor;
  const WorkHoursFilterSelector({super.key, required this.rows, required this.mode,
    this.selectedKey, this.onChanged,this.employeeActive=const {},this.choiceColor});

  @override
  Widget build(BuildContext context) {
    final keys = workHoursFilterKeys(rows, mode,employeeActive:employeeActive);
    final effective = keys.contains(selectedKey) ? selectedKey : null;
    const all = 'all';
    String encoded(String key) => 'key:$key';
    final value = effective == null ? all : encoded(effective);
    return DropdownButtonFormField<String>(
      // initialValue belongs to FormField state; replace the state if the
      // upstream mode/selection changes or a selected value vanishes.
      key: ValueKey((mode, value)),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: mode.filterLabel,
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: Colors.white,
        isDense: true,
      ),
      items: [
        DropdownMenuItem(value: all, child: Text(mode.allLabel)),
        for (final key in keys)
          DropdownMenuItem(value: encoded(key), child: Row(children:[
            if(choiceColor!=null && key.isNotEmpty) ...[
              Container(width:18,height:18,color:choiceColor!(key)),const SizedBox(width:8)],
            Expanded(child:Text(key.isEmpty ? mode.missingLabel : key,maxLines:1,overflow:TextOverflow.ellipsis)),
          ])),
      ],
      onChanged: onChanged == null || keys.isEmpty ? null : (choice) {
        if (choice != null) onChanged!(choice == all ? null : choice.substring(4));
      },
    );
  }
}

/// Flatten headers and records, so large worker/project groups remain lazy.
class WorkHoursGroupedList extends StatelessWidget {
  final List<List<String>> rows;
  final WorkHoursSort mode;
  final String? selectedKey;
  final Widget Function(List<String>, int) recordBuilder;
  final Map<String,bool> employeeActive;
  const WorkHoursGroupedList({super.key, required this.rows, required this.mode,
    this.selectedKey, required this.recordBuilder,this.employeeActive=const {}});

  @override
  Widget build(BuildContext context) {
    final entries = <Object>[
      for (final group in groupWorkHours(rows, mode, selectedKey: selectedKey,employeeActive:employeeActive)) ...[group, ...group.records]
    ];
    return ListView.builder(
      key: ValueKey(('work-hours', mode, selectedKey)),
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
