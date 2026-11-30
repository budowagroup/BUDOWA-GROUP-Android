/// Only the two known TEST workbooks can authorize writes.
const expectedTestBooks = <String, String>{
  'hours': '1pY6rcSlodNlXFRcu_UYqFnc9DB9zuIFFsoChX1Zmb_Y',
  'finance': '1l5eB0EafcIBfwosO_o5s6TYiUOvqek6uuo037DoHeGk',
};

/// Server health contract for the BUDOWA GROUP Android TEST client.
/// Older API v0.4 responses default to read-only.
class ApiHealthStatus {
  final String role;
  final String version;
  final String dataSource;
  final bool canWriteTest;
  final bool canWriteOpenWorkHours;

  const ApiHealthStatus({
    required this.role,
    required this.version,
    required this.dataSource,
    required this.canWriteTest,
    this.canWriteOpenWorkHours = false,
  });

  factory ApiHealthStatus.fromResponse(Map<String, dynamic> response) {
    final role = response['role'];
    if (response['ok'] != true || (role != 'owner' && role != 'admin')) {
      throw const FormatException('Некоректні права доступу в API');
    }

    final capabilities = response['capabilities'];
    final books = response['testBooks'];
    final verifiedBooks = books is Map &&
        expectedTestBooks.entries.every((entry) => books[entry.key] == entry.value);
    final isCurrentVersion = response['version'] == '0.8';
    final authorizedRole = role == 'owner' ||
        (role == 'admin' && response['adminPinVerified'] == true &&
         response['adminPinRequired'] == false);
    final canWrite = isCurrentVersion && verifiedBooks && authorizedRole &&
        response['dataSource'] == 'BG TEST Android API' &&
        capabilities is Map &&
        capabilities['write'] == true &&
        capabilities['create'] == true &&
        capabilities['update'] == true;

    final rawVersion = response['version'];
    final version = rawVersion is String &&
            RegExp(r'^[0-9.]{1,12}$').hasMatch(rawVersion)
        ? rawVersion
        : 'невідома';

    // A legacy API may not report its source. Never guess the workbook.
    final dataSource = response['dataSource'] == 'BG TEST Android API' &&
        (!isCurrentVersion || verifiedBooks)
        ? 'BG TEST Android API'
        : 'не підтверджено';

    return ApiHealthStatus(
      role: role,
      version: version,
      dataSource: dataSource,
      canWriteTest: canWrite,
      canWriteOpenWorkHours: canWrite && capabilities is Map &&
          capabilities['openWorkHours'] == true,
    );
  }
}
