import 'package:flutter/material.dart';
import 'work_hours_sort.dart' show compareSortNames;
import 'sheet_record_editor.dart' show parseRecordDate;

enum OperationsSort { date, buyer, category, project }

extension OperationsSortLabel on OperationsSort {
  String get label => switch (this) {
    OperationsSort.date => 'За датою',
    OperationsSort.buyer => 'За закупівельником',
    OperationsSort.category => 'За категорією',
    OperationsSort.project => 'За об’єктом',
  };
  bool get supportsFilter => this != OperationsSort.date;
  String get filterLabel => switch (this) {
    OperationsSort.date => 'Дата',
    OperationsSort.buyer => 'Закупівельник',
    OperationsSort.category => 'Категорія',
    OperationsSort.project => 'Об’єкт',
  };
  String get allLabel => switch (this) {
    OperationsSort.date => 'Усі дати',
    OperationsSort.buyer => 'Усі закупівельники',
    OperationsSort.category => 'Усі категорії',
    OperationsSort.project => 'Усі об’єкти',
  };
  IconData get icon => switch (this) {
    OperationsSort.date => Icons.calendar_today,
    OperationsSort.buyer => Icons.person_outline,
    OperationsSort.category => Icons.category_outlined,
    OperationsSort.project => Icons.location_on_outlined,
  };
  String get missingLabel => switch (this) {
    OperationsSort.date => 'Без дати',
    OperationsSort.buyer => 'Без закупівельника',
    OperationsSort.category => 'Без категорії',
    OperationsSort.project => 'Без об’єкта',
  };
  int get column => switch (this) {
    OperationsSort.date => 1,
    OperationsSort.buyer => 2,
    OperationsSort.category => 6,
    OperationsSort.project => 7,
  };
}

class OperationsGroup {
  final String label;
  final List<List<String>> records;
  const OperationsGroup(this.label, this.records);
}

String _cell(List<String> row, int column) =>
    column < row.length ? row[column].trim() : '';

int _compareGroupKeys(String a, String b, OperationsSort mode) {
  if (a.isEmpty != b.isEmpty) return a.isEmpty ? 1 : -1;
  if (mode == OperationsSort.category) {
    final otherA = a.toLowerCase() == 'інше';
    final otherB = b.toLowerCase() == 'інше';
    if (otherA != otherB) return otherA ? 1 : -1;
  }
  return compareSortNames(a, b);
}

/// Distinct values from the loaded operations, including historical values.
List<String> operationsFilterKeys(List<List<String>> source, OperationsSort mode) {
  if (!mode.supportsFilter) return [];
  final keys = <String>{
    for (final row in source)
      if (row.any((value) => value.trim().isNotEmpty)) _cell(row, mode.column),
  }.toList();
  keys.sort((a, b) => _compareGroupKeys(a, b, mode));
  return keys;
}

/// Sort only the presentation, retaining original row objects for safe edits.
/// Within groups, retain the existing newest-first ordering.
List<OperationsGroup> groupOperations(List<List<String>> source, OperationsSort mode, {String? selectedKey}) {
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
  final ordered = indexed.map((entry) => entry.value).toList();
  if (mode == OperationsSort.date) return [OperationsGroup('', ordered)];
  final grouped = <String, List<List<String>>>{};
  for (final row in ordered) {
    final key = _cell(row, mode.column);
    grouped.putIfAbsent(key, () => <List<String>>[]).add(row);
  }
  // Null means all, whereas '' identifies a genuinely missing field.
  // If a refresh removes the selected group, show all rather than a blank list.
  final keys = selectedKey != null && grouped.containsKey(selectedKey)
      ? <String>[selectedKey]
      : (grouped.keys.toList()..sort((a, b) => _compareGroupKeys(a, b, mode)));
  return [
    for (final key in keys)
      OperationsGroup(key.isEmpty ? mode.missingLabel : key, grouped[key]!)
  ];
}


class OperationsSortSelector extends StatelessWidget {
  final OperationsSort value;
  final ValueChanged<OperationsSort>? onChanged;
  const OperationsSortSelector({super.key, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<OperationsSort>(
    initialValue: value,
    isExpanded: true,
    decoration: const InputDecoration(
      labelText: 'Сортування',
      border: OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white,
      isDense: true,
    ),
    items: OperationsSort.values.map((mode) => DropdownMenuItem(
      value: mode,
      child: Text(mode.label),
    )).toList(),
    onChanged: onChanged == null ? null : (mode) {
      if (mode != null) onChanged!(mode);
    },
  );
}

/// The dependent dropdown selects exactly one group or all operations.
class OperationsFilterSelector extends StatelessWidget {
  final List<List<String>> rows;
  final OperationsSort mode;
  final String? selectedKey;
  final ValueChanged<String?>? onChanged;
  final Color Function(String)? choiceColor;
  const OperationsFilterSelector({super.key, required this.rows, required this.mode,
    this.selectedKey, this.onChanged,this.choiceColor});

  @override
  Widget build(BuildContext context) {
    if (!mode.supportsFilter) return const SizedBox.shrink();
    final keys = operationsFilterKeys(rows, mode);
    final effective = keys.contains(selectedKey) ? selectedKey : null;
    const all = 'all';
    String encoded(String key) => 'key:$key';
    final value = effective == null ? all : encoded(effective);
    return DropdownButtonFormField<String>(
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

class OperationsGroupedList extends StatelessWidget {
  final List<List<String>> rows;
  final OperationsSort mode;
  final String? selectedKey;
  final Widget Function(List<String>, int) recordBuilder;
  const OperationsGroupedList({super.key, required this.rows, required this.mode,
    this.selectedKey, required this.recordBuilder});

  @override
  Widget build(BuildContext context) {
    final entries = <Object>[
      for (final group in groupOperations(rows, mode, selectedKey: selectedKey)) ...[
        if (group.label.isNotEmpty) group,
        ...group.records,
      ]
    ];
    return ListView.builder(
      key: ValueKey(('operations', mode, selectedKey)),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final item = entries[index];
        if (item is OperationsGroup) {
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
