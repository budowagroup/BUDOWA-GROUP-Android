import 'package:flutter_test/flutter_test.dart';
import 'package:budowa_group/api_health_status.dart';

void main() {
  test('unfinished work hours require explicit server capability and verified TEST access', () {
    final response = <String,dynamic>{
      'ok': true, 'role': 'owner', 'version': '0.8',
      'testBooks': expectedTestBooks, 'dataSource': 'BG TEST Android API',
      'capabilities': {'write': true, 'create': true, 'update': true},
    };
    expect(ApiHealthStatus.fromResponse(response).canWriteOpenWorkHours, isFalse);
    response['capabilities']['openWorkHours'] = true;
    expect(ApiHealthStatus.fromResponse(response).canWriteOpenWorkHours, isTrue);
    response['testBooks'] = {...expectedTestBooks, 'hours': 'other'};
    expect(ApiHealthStatus.fromResponse(response).canWriteOpenWorkHours, isFalse);
  });

  test('v0.4 health has no write permission or confirmed source', () {
    final health = ApiHealthStatus.fromResponse({
      'ok': true, 'role': 'owner', 'version': '0.4',
    });
    expect(health.canWriteTest, isFalse);
    expect(health.dataSource, 'не підтверджено');
    expect(health.version, '0.4');
  });

  test('v0.5 owner is read-only in this APK', () {
    final health = ApiHealthStatus.fromResponse({
      'ok': true, 'role': 'owner', 'version': '0.5',
      'dataSource': 'BG TEST Android API',
      'capabilities': {'write': true, 'create': true, 'update': true},
    });
    expect(health.canWriteTest, isFalse);
    expect(health.dataSource, 'BG TEST Android API');
  });

  test('v0.6 owner is read-only in this APK', () {
    final health = ApiHealthStatus.fromResponse({
      'ok': true, 'role': 'owner', 'version': '0.6',
      'dataSource': 'BG TEST Android API',
      'capabilities': {'write': true, 'create': true, 'update': true},
    });
    expect(health.canWriteTest, isFalse);
  });

  test('legacy admin is read-only despite server write flags', () {
    final health = ApiHealthStatus.fromResponse({
      'ok': true, 'role': 'admin', 'version': '0.5',
      'dataSource': 'BG TEST Android API',
      'capabilities': {'write': true, 'create': true, 'update': true},
    });
    expect(health.canWriteTest, isFalse);
  });

  test('v0.8 admin requires verified PIN, both TEST IDs, and all capabilities', () {
    final response = <String, dynamic>{
      'ok': true, 'role': 'admin', 'version': '0.8',
      'testBooks': expectedTestBooks,
      'dataSource': 'BG TEST Android API',
      'adminPinVerified': true, 'adminPinRequired': false,
      'capabilities': {'write': true, 'create': true, 'update': true},
    };
    expect(ApiHealthStatus.fromResponse(response).canWriteTest, isTrue);
    response['adminPinVerified'] = false;
    expect(ApiHealthStatus.fromResponse(response).canWriteTest, isFalse);
    response['adminPinVerified'] = true;
    response['adminPinRequired'] = true;
    expect(ApiHealthStatus.fromResponse(response).canWriteTest, isFalse);
    response['adminPinRequired'] = false;
    response['capabilities'] = {'write': true, 'create': true, 'update': false};
    expect(ApiHealthStatus.fromResponse(response).canWriteTest, isFalse);
    response['capabilities'] = {'write': true, 'create': true, 'update': true};
    response['version'] = '0.6';
    expect(ApiHealthStatus.fromResponse(response).canWriteTest, isFalse);
  });

  test('v0.8 owner requires explicit TEST caps and IDs but not an admin PIN', () {
    final health = ApiHealthStatus.fromResponse({
      'ok': true, 'role': 'owner', 'version': '0.8',
      'testBooks': expectedTestBooks,
      'dataSource': 'BG TEST Android API',
      'capabilities': {'write': true, 'create': true, 'update': true},
    });
    expect(health.canWriteTest, isTrue);
  });

  test('wrong or missing TEST workbook IDs prevent any write', () {
    for (final role in ['owner', 'admin']) {
      final r = <String, dynamic>{
        'ok': true, 'role': role, 'version': '0.8',
        'dataSource': 'BG TEST Android API',
        'adminPinVerified': true, 'adminPinRequired': false,
        'capabilities': {'write': true, 'create': true, 'update': true},
      };
      expect(ApiHealthStatus.fromResponse(r).canWriteTest, isFalse);
      r['testBooks'] = {...expectedTestBooks, 'finance': 'other-workbook'};
      expect(ApiHealthStatus.fromResponse(r).canWriteTest, isFalse);
      r['testBooks'] = expectedTestBooks;
      expect(ApiHealthStatus.fromResponse(r).canWriteTest, isTrue);
      r['version'] = '0.7';
      expect(ApiHealthStatus.fromResponse(r).canWriteTest, isFalse);
    }
  });

  test('partial flags fail closed', () {
    for (final flags in [
      {'write': true, 'create': true},
      {'write': true, 'update': true},
      {'write': true, 'create': true, 'update': false},
      <String, bool>{},
    ]) {
      final health = ApiHealthStatus.fromResponse({
        'ok': true, 'role': 'owner', 'version': '0.8',
        'testBooks': expectedTestBooks,
        'dataSource': 'BG TEST Android API', 'capabilities': flags,
      });
      expect(health.canWriteTest, isFalse);
    }
  });

  test('owner cannot write through an unrecognized TEST server source', () {
    final response = {
      'ok': true,
      'role': 'owner',
      'version': '0.5',
      'dataSource': 'UNKNOWN',
      'capabilities': {'write': true, 'create': true, 'update': true},
    };
    expect(ApiHealthStatus.fromResponse(response).canWriteTest, isFalse);
    response['dataSource'] = 'BG TEST Android API';
    response['version'] = '0.4';
    expect(ApiHealthStatus.fromResponse(response).canWriteTest, isFalse);
  });

  test('unrecognized roles or failed health cannot authorize access', () {
    for (final role in ['viewer', 'none', null]) {
      expect(
        () => ApiHealthStatus.fromResponse({'ok': true, 'role': role}),
        throwsFormatException,
      );
    }
    expect(
      () => ApiHealthStatus.fromResponse({'ok': false, 'role': 'owner'}),
      throwsFormatException,
    );
  });

  test('unknown version or source are labeled unverified', () {
    final health = ApiHealthStatus.fromResponse({
      'ok': true, 'role': 'owner',
      'version': '0.5<bad>', 'dataSource': 'LIVE',
    });
    expect(health.version, 'невідома');
    expect(health.dataSource, 'не підтверджено');
  });
}
