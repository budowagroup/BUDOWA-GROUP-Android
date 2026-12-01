import 'work_hours_sort.dart' show compareSortNames;
/// Reference values for production write forms, retrieved from the same authorized
/// Google Apps Script API as all accounting records. No mutation is performed.
class LookupSpec {
  final int formColumn;
  final String book;
  final String tab;
  final int sourceColumn;
  final bool required;
  final int? lastRow;

  const LookupSpec(
    this.formColumn, this.book, this.tab, this.sourceColumn, {
    this.required = false, this.lastRow,
  });
}

List<LookupSpec> lookupSpecsFor(String book, String tab) {
  if (book == 'hours' && tab == 'Робочі години') {
    return const [
      LookupSpec(1, 'hours', 'Працівники', 5, required: true, lastRow: 53),
      LookupSpec(2, 'hours', 'Обʼєкти', 4, required: true, lastRow: 53),
    ];
  }
  if (book == 'hours' && tab == 'Історія ставок') {
    return const [
      LookupSpec(0, 'hours', 'Працівники', 0, required: true, lastRow: 53),
    ];
  }
  if (book == 'finance' && tab == 'Операції') {
    return const [
      LookupSpec(2, 'finance', 'Закупівельники', 0, required: true, lastRow: 103),
      LookupSpec(6, 'finance', 'Довідники', 0, lastRow: 51),
      LookupSpec(7, 'finance', 'Довідники', 1, lastRow: 53),
    ];
  }
  return const [];
}

Map<String, Object> lookupReadRequest(
  String book, String tab, int start, {int limit = 100}
) => {
  'action': 'read',
  'book': book,
  'tab': tab,
  'start': start,
  'limit': limit,
};

/// Fetch every page of the small reference tables, retaining exact spelling.
/// Never use hardcoded employee names, projects, or purchasing agents.
Future<Map<int, List<String>>> loadLookupOptions(
  String book,
  String tab,
  Future<Map<String, dynamic>> Function(Map<String, dynamic>) read,
) async {
  final specs = lookupSpecsFor(book, tab);
  final cached = <String, List<List<dynamic>>>{};
  final unique = <String,LookupSpec>{};
  final bounds = <String,int>{};
  for (final spec in specs) {
    final key = '${spec.book}/${spec.tab}';
    unique[key] = spec;
    final bound = spec.lastRow ?? 503;
    if (bound > (bounds[key] ?? 0)) bounds[key] = bound;
  }
  // Independent reference tabs can be loaded at the same time. Read only
  // the ranges actually used by the Google Sheets validation rules.
  await Future.wait(unique.entries.map((entry) async {
    final spec = entry.value;
    final collected = <List<dynamic>>[];
    final last = bounds[entry.key]!;
    var start = 4;
    while (start <= last) {
      final remain = last - start + 1;
      final limit = remain < 100 ? remain : 100;
      final response = await read(lookupReadRequest(spec.book,spec.tab,start,limit:limit));
      if (response['ok'] != true) {
        throw const FormatException('Сервер не підтвердив довідник');
      }
      final raw = response['rows'];
      if (raw is! List || raw.length > limit || raw.any((item) => item is! List)) {
        throw const FormatException('Некоректні дані довідника');
      }
      collected.addAll(raw.cast<List>().map((row) => List<dynamic>.from(row)));
      if (raw.length < limit) break;
      start += raw.length;
    }
    cached[entry.key] = collected;
  }));
  final result = <int, List<String>>{};
  for (final spec in specs) {
    final source = cached['${spec.book}/${spec.tab}']!;
    final seen = <String>{};
    for (final row in source.take(spec.lastRow == null ? source.length : spec.lastRow! - 3)) {
      final value = spec.sourceColumn < row.length
          ? (row[spec.sourceColumn] ?? '').toString().trim()
          : '';
      if (value.isNotEmpty) seen.add(value);
    }
    // Preserve the order of the actual Google Sheets reference list.
    final options = seen.toList();
    if (spec.book=='hours' && spec.tab=='Працівники') {
      final statuses=<String,bool>{
        for(final row in source)
          if(row.length>3 && row[0].toString().trim().isNotEmpty)
            row[0].toString().trim():row[3].toString().trim()=='Так'
      };
      options.sort((a,b) {
        final aa=statuses[a]!=false,bb=statuses[b]!=false;
        return aa!=bb ? (aa?-1:1) : compareSortNames(a,b);
      });
    }
    if (options.isEmpty && spec.required) {
      throw FormatException('Довідник «${spec.tab}» порожній');
    }
    result[spec.formColumn] = options;
  }
  if (book == 'hours' && tab == 'Робочі години') {
    result[10] = paymentMonths;
    result[12] = paymentMonths;
  }
  return result;
}

// Exact current validation values in K/M of the reference spreadsheet.
const paymentMonths = ['СЕРПЕНЬ 2026', 'ВЕРЕСЕНЬ 2026', 'ЖОВТЕНЬ 2026',
  'ЛИСТОПАД 2026', 'ГРУДЕНЬ 2026'];

