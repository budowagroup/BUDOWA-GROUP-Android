import 'dart:convert';
import 'package:crypto/crypto.dart';

/// SHA-256 fingerprints of the two known original workbook IDs.
const expectedLiveBookDigests = <String, String>{
  'hours': '528dd0f7a7256b68055dc28457a37620edd35f659f8d7c9b08d4aaa25b7524e0',
  'finance': '8fa07b6adeec90c9b3ee3b77157e00938a8ebcff6afed534f2cfd2d91a7859f1',
};

/// Server health contract for the BUDOWA GROUP Android production client.
/// Older API v0.4 responses default to read-only.
class ApiHealthStatus {
  final String role;
  final String version;
  final String dataSource;
  final bool canWriteLive;
  final bool canWriteOpenWorkHours;
  final int maxReadRows;

  const ApiHealthStatus({
    required this.role,
    required this.version,
    required this.dataSource,
    required this.canWriteLive,
    this.canWriteOpenWorkHours = false,
    this.maxReadRows = 100,
  });

  factory ApiHealthStatus.fromResponse(
    Map<String, dynamic> response, {
    Map<String, String> expectedBookDigests = expectedLiveBookDigests,
  }) {
    final role = response['role'];
    if (response['ok'] != true || (role != 'owner' && role != 'admin')) {
      throw const FormatException('Некоректні права доступу в API');
    }

    final capabilities = response['capabilities'];
    final books = response['liveBooks'];
    final verifiedBooks = books is Map &&
        expectedBookDigests.length == 2 &&
        ['hours', 'finance'].every((key) =>
            books[key] is String &&
            sha256.convert(utf8.encode(books[key] as String)).toString() ==
                expectedBookDigests[key]);
    final isCurrentVersion = response['version'] == '1.0' &&
        response['environment'] == 'production';
    final authorizedRole = role == 'owner' ||
        (role == 'admin' && response['adminPinVerified'] == true &&
         response['adminPinRequired'] == false);
    final canWrite = isCurrentVersion && verifiedBooks && authorizedRole &&
        response['dataSource'] == 'BG Production Android API' &&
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
    final dataSource = response['dataSource'] == 'BG Production Android API' &&
        (isCurrentVersion && verifiedBooks)
        ? 'BG Production Android API'
        : 'не підтверджено';

    return ApiHealthStatus(
      role: role,
      version: version,
      dataSource: dataSource,
      canWriteLive: canWrite,
      maxReadRows: dataSource == 'BG Production Android API' && authorizedRole &&
          capabilities is Map && capabilities['maxReadRows'] == 500 ? 500 : 100,
      canWriteOpenWorkHours: canWrite &&
          capabilities['openWorkHours'] == true,
    );
  }
}

