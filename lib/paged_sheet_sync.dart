/// A page retains its physical spreadsheet row numbers, original response,
/// and matching color cells. Blank gaps are not removed.
class SheetReadPage {
  final int start;
  final List<List<String>> rows;
  final Map<String, dynamic> response;
  final Object? styles;
  const SheetReadPage(this.start, this.rows, this.response, this.styles);
}

/// A metadata-aware read does not cap the number of records at pageSize.
/// The old server contract is supported, with its previous safety limit.
Future<List<SheetReadPage>> readSheetPages({
  required int startRow,
  required int pageSize,
  required Future<Map<String, dynamic>> Function(int, int, bool) read,
  bool Function()? isCurrent,
}) async {
  final pages = <SheetReadPage>[];
  int? lastRow;
  var start = startRow;
  for (var index = 0; ; index++) {
    if (isCurrent != null && !isCurrent()) {
      throw StateError('Синхронізацію скасовано');
    }
    if (lastRow == null && index >= 100) {
      throw const FormatException('Досягнуто межі старого API; дані неповні.');
    }
    final remaining = lastRow == null ? pageSize : lastRow - start + 1;
    final limit = remaining < pageSize ? remaining : pageSize;
    final response = await read(start, limit, index == 0);
    if (response['ok'] != true) {
      throw const FormatException('Сервер не підтвердив читання');
    }
    if (index == 0 && response.containsKey('lastDataRow')) {
      final last = response['lastDataRow'];
      if (last is! int || last < startRow - 1) {
        throw const FormatException('Некоректна межа рядків API');
      }
      lastRow = last;
    }
    final raw = response['rows'];
    if (raw is! List || raw.length > limit || raw.any((row) => row is! List)) {
      throw const FormatException('Некоректний формат рядків API');
    }
    var count = raw.length;
    if (lastRow != null) {
      final expected = lastRow - start + 1;
      final needed = expected <= 0 ? 0 : expected < limit ? expected : limit;
      if (count < needed) throw const FormatException('Дані API неповні');
      count = needed;
    }
    final rows = raw.take(count).map<List<String>>((row) =>
        (row as List).map<String>((value) => value == null ? '' : '$value').toList()
    ).toList();
    final styles = response['cellStyles'];
    pages.add(SheetReadPage(start, rows, response,
        styles is List && styles.length == raw.length
            ? styles.take(count).toList() : null));
    if (lastRow != null) {
      if (start + count - 1 >= lastRow) break;
    } else if (count < limit) {
      break;
    }
    start += count;
  }
  return pages;
}

/// Old async reads must never overwrite a new account, tab, or editor state.
class SheetSyncGate {
  int _revision = 0;
  bool active = false;
  int? begin() {
    if (active) return null;
    active = true;
    return ++_revision;
  }
  bool isCurrent(int revision) => active && revision == _revision;
  void finish(int revision) {
    if (isCurrent(revision)) active = false;
  }
  void cancel() {
    ++_revision;
    active = false;
  }
}
