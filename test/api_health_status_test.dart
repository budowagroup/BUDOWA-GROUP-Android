import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budowa_group/api_health_status.dart';

const fakeBooks = {'hours': 'mock-hours-live', 'finance': 'mock-finance-live'};
final fakeDigests = fakeBooks.map((key,value) =>
    MapEntry(key, sha256.convert(utf8.encode(value)).toString()));
ApiHealthStatus verify(Map<String,dynamic> response) =>
    ApiHealthStatus.fromResponse(response,expectedBookDigests:fakeDigests);

Map<String,dynamic> valid({String role='owner'}) => {
  'ok':true,'role':role,'version':'1.0','environment':'production',
  'liveBooks':fakeBooks,'dataSource':'BG Production Android API',
  'adminPinVerified':true,'adminPinRequired':false,
  'capabilities':<String,dynamic>{'write':true,'create':true,'update':true,'openWorkHours':true},
};

void main(){
  test('default production fingerprints reject mock books',(){
    expect(ApiHealthStatus.fromResponse(valid()).canWriteLive,isFalse);
    expect(ApiHealthStatus.fromResponse(valid()).dataSource,'не підтверджено');
    expect(expectedLiveBookDigests.keys.toSet(), {'hours','finance'});
    expect(expectedLiveBookDigests.values.every((x)=>RegExp(r'^[a-f0-9]{64}$').hasMatch(x)),true);
  });
  test('owner permits writes only with exact live IDs and production version',(){
    final response=valid();
    expect(verify(response).canWriteLive,isTrue);
    for(final invalid in [
      {'environment':'test'}, {'version':'0.8'}, {'dataSource':'BG TEST Android API'},
      {'liveBooks':{}},
      {'liveBooks':{...fakeBooks,'finance':'wrong'}},
      {'liveBooks':{...fakeBooks,'hours':'wrong'}},
    ]){
      final h=verify({...response,...invalid});
      expect(h.canWriteLive,isFalse);
      expect(h.dataSource,'не підтверджено');
    }
  });
  test('legacy TEST server cannot authorize reading or writing originals',(){
    final health=verify({
      'ok':true,'role':'owner','version':'0.8','dataSource':'BG TEST Android API',
      'testBooks':{'hours':'1pY6rcSlodNlXFRcu_UYqFnc9DB9zuIFFsoChX1Zmb_Y','finance':'1l5eB0EafcIBfwosO_o5s6TYiUOvqek6uuo037DoHeGk'},
      'capabilities':{'write':true,'create':true,'update':true},
    });
    expect(health.canWriteLive,isFalse);
    expect(health.dataSource,'не підтверджено');
  });
  test('production admins require personal PIN and complete server flags',(){
    final response=valid(role:'admin');
    expect(verify(response).canWriteLive,isTrue);
    expect(verify({...response,'adminPinVerified':false}).canWriteLive,isFalse);
    expect(verify({...response,'adminPinRequired':true}).canWriteLive,isFalse);
    for(final flags in [
      {'write':true,'create':true}, {'write':true,'update':true},
      {'write':false,'create':true,'update':true}, <String,bool>{},
    ]){
      final h=verify({...response,'capabilities':flags});
      expect(h.canWriteLive,isFalse);
      expect(h.canWriteOpenWorkHours,isFalse);
    }
  });
  test('unfinished shifts require explicit capability',(){
    final response=valid();
    expect(verify(response).canWriteOpenWorkHours,isTrue);
    response['capabilities']['openWorkHours']=false;
    expect(verify(response).canWriteOpenWorkHours,isFalse);
  });
  test('unauthorized roles or failed health are denied',(){
    for(final r in ['viewer','none',null]){
      expect(()=>verify({...valid(),'role':r}),throwsFormatException);
    }
    expect(()=>verify({...valid(),'ok':false}),throwsFormatException);
  });
  test('bulk page capability requires verified production source and role',(){
    final response=valid();
    expect(verify(response).maxReadRows,100);
    response['capabilities']['maxReadRows']=500;
    expect(verify(response).maxReadRows,500);
    expect(verify({...response,'environment':'test'}).maxReadRows,100);
    expect(verify({...response,'role':'admin','adminPinVerified':false}).maxReadRows,100);
    response['capabilities']['maxReadRows']=100000;
    expect(verify(response).maxReadRows,100);
  });
}

