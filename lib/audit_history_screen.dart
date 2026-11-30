import 'package:flutter/material.dart';

/// Owner-only UI; the backend separately enforces this permission on every page.
class AuditHistoryScreen extends StatefulWidget {
  final Future<Map<String, dynamic>> Function(String book, int? beforeRow)
      loadPage;
  const AuditHistoryScreen({super.key, required this.loadPage});

  @override
  State<AuditHistoryScreen> createState() => _AuditHistoryScreenState();
}

class _AuditHistoryScreenState extends State<AuditHistoryScreen> {
  String book = 'hours';
  List<Map<String, dynamic>> events = [];
  int? nextBeforeRow;
  bool loading = false;
  String? error;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    load(reset: true);
  }

  Future<void> load({required bool reset}) async {
    final currentGeneration = ++generation;
    final selectedBook = book;
    final cursor = reset ? null : nextBeforeRow;
    setState(() {
      loading = true;
      error = null;
      if (reset) {
        events = [];
        nextBeforeRow = null;
      }
    });
    try {
      final result = await widget.loadPage(selectedBook, cursor);
      final raw = result['events'];
      if (raw is! List || raw.any((item) => item is! Map)) {
        throw const FormatException('Некоректний журнал API');
      }
      final page = raw.map((item) => Map<String, dynamic>.from(item as Map)).toList();
      if (!mounted || currentGeneration != generation) return;
      setState(() {
        events.addAll(page);
        nextBeforeRow = result['nextBeforeRow'] is int
            ? result['nextBeforeRow'] as int : null;
      });
    } catch (e) {
      if (mounted && currentGeneration == generation) {
        setState(() => error = '$e');
      }
    } finally {
      if (mounted && currentGeneration == generation) {
        setState(() => loading = false);
      }
    }
  }

  String timeLabel(dynamic value) {
    final parsed = DateTime.tryParse('$value')?.toLocal();
    if (parsed == null) return '$value';
    String two(int number) => number.toString().padLeft(2, '0');
    return '${two(parsed.day)}.${two(parsed.month)}.${parsed.year} '
        '${two(parsed.hour)}:${two(parsed.minute)}:${two(parsed.second)}';
  }

  String statusLabel(dynamic value) {
    switch (value) {
      case 'DONE': return 'Збережено';
      case 'PENDING': return 'Очікує перевірки';
      case 'ROLLED_BACK': return 'Скасовано через помилку';
      case 'CHECK_MANUALLY': return 'Потрібна ручна перевірка';
      default: return '$value';
    }
  }

  String shown(dynamic value) => value == null || '$value'.isEmpty ? '—' : '$value';

  Widget eventCard(Map<String, dynamic> entry) {
    final target = '${entry['target'] ?? ''}'.split(':').last;
    final created = entry['action'] == 'create';
    final changes = entry['changes'];
    final role = entry['role'] == 'owner' ? 'Власник'
        : entry['role'] == 'admin' ? 'Адміністратор' : 'Роль не записана';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(created ? 'Додавання • $target' : 'Редагування • $target',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('Коли: ${timeLabel(entry['time'])}'),
          Text('Хто: ${shown(entry['actor'])} ($role)'),
          Text('Рядок: ${shown(entry['rowNumber'])} • ${statusLabel(entry['status'])}'),
          const Divider(),
          if (entry['hasDetails'] != true)
            const Text('Деталі зміни не записані')
          else if (changes is List && changes.isEmpty)
            const Text('Значення полів не змінилися')
          else if (changes is List)
            for (final change in changes)
              if (change is Map)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text(created
                      ? "${shown(change['field'])}: ${shown(change['after'])}"
                      : "${shown(change['field'])}: ${shown(change['before'])} → ${shown(change['after'])}"),
                ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Історія дій • TEST'),
        actions: [IconButton(onPressed: loading ? null : () => load(reset: true),
            icon: const Icon(Icons.refresh), tooltip: 'Оновити')],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'hours', label: Text('Години')),
                ButtonSegment(value: 'finance', label: Text('Фінанси')),
              ],
              selected: {book},
              onSelectionChanged: (selected) {
                if (selected.first == book) return;
                setState(() => book = selected.first);
                load(reset: true);
              },
            ),
            if (loading) const LinearProgressIndicator(),
            if (error != null)
              Padding(padding: const EdgeInsets.all(8),
                child: Text(error!, style: const TextStyle(color: Colors.red))),
            Expanded(
              child: events.isEmpty && !loading && error == null && nextBeforeRow == null
                  ? const Center(child: Text('Історія поки порожня'))
                  : ListView(
                      children: [
                        for (final event in events) eventCard(event),
                        if (nextBeforeRow != null)
                          OutlinedButton(
                            onPressed: loading ? null : () => load(reset: false),
                            child: const Text('Показати попередні записи'),
                          ),
                      ],
                    ),
            ),
          ]),
        ),
      ),
    );
  }
}
