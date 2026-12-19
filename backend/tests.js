
'use strict';
const fs=require('node:fs');
const vm=require('node:vm');
const assert=require('node:assert/strict');
const source=fs.readFileSync(__dirname+'/Code.gs','utf8')+'\n'+fs.readFileSync(__dirname+'/AdminPin.gs','utf8');
const props={
  GOOGLE_OAUTH_CLIENT_ID:'test.apps.googleusercontent.com',
  ENABLE_LIVE_WRITES:'false',
  READ_ONLY_ADMINS:'admin@example.com, other@example.com',
};
const opened=[];
const ctx={
  Date,JSON,Number,Object,String,Array,Error,RegExp,Math,
  PropertiesService:{getScriptProperties:()=>({
    getProperty:name=>props[name]??null,
  })},
  SpreadsheetApp:{openById:id=>{
    opened.push(id);
    return {getSheetByName:name=>({getMaxRows:()=>100,getMaxColumns:()=>6,
      getRange:row=>({getDisplayValues:()=>name==='Працівники'&&row===3
        ? [['Працівник','Посада','Ставка netto/год','Активний','Примітка','Активні працівники']]
        : [['value']]})})};
  }},
  Utilities:{
    parseDate:iso=>new Date(iso+'T00:00:00Z'),
    formatDate:d=>d.toISOString().slice(0,10),
  },
  ContentService:{MimeType:{JSON:'json'},createTextOutput:body=>({
    text:body,setMimeType:function(){return this;}
  })},
};
vm.createContext(ctx);
vm.runInContext(source,ctx,{filename:'Code.gs'});
let count=0;
function test(label,callback){callback();count++;console.log('PASS '+label);}
function fails(fn,msg){assert.throws(fn,e=>e.message===msg,msg);}
test('valid leap date',()=>assert.equal(ctx.bgIso_('2028-02-29'),'2028-02-29'));
test('invalid date',()=>fails(()=>ctx.bgIso_('2026-02-29'),'INVALID_DATE'));
test('wrong date format',()=>fails(()=>ctx.bgIso_('29.02.2028'),'INVALID_DATE'));
test('time conversion',()=>assert.equal(ctx.bgTime_('12:00'),0.5));
test('invalid time',()=>fails(()=>ctx.bgTime_('24:00'),'INVALID_TIME'));
test('zero allowed',()=>assert.equal(ctx.bgNumber_('0',false),0));
test('zero positive rejected',()=>fails(()=>ctx.bgNumber_('0',true),'INVALID_NUMBER'));
test('negative rejected',()=>fails(()=>ctx.bgNumber_('-2',false),'INVALID_NUMBER'));
test('formula rejected',()=>fails(()=>ctx.bgText_('=IMPORTXML(...)'),'FORMULA_INPUT_FORBIDDEN'));
test('owner role',()=>assert.equal(ctx.bgRole_('BIURO.BUDOWA.GROUP@GMAIL.COM'),'owner'));
test('admin role',()=>assert.equal(ctx.bgRole_('ADMIN@example.com'),'admin'));
test('unknown role',()=>assert.equal(ctx.bgRole_('stranger@example.com'),'none'));
test('finance date is a native date',()=>assert.equal(
  ctx.bgValue_({book:'finance',tab:'Операції',spreadsheet:{getSpreadsheetTimeZone:()=> 'Europe/Warsaw'}},1,'2026-11-20').toISOString().slice(0,10),'2026-11-20'));
test('TEST hours ID absent',()=>assert(!source.includes('1pY6rcSlodNlXFRcu_UYqFnc9DB9zuIFFsoChX1Zmb_Y')));
test('TEST finance ID absent',()=>assert(!source.includes('1l5eB0EafcIBfwosO_o5s6TYiUOvqek6uuo037DoHeGk')));
test('cannot inject spreadsheet ID',()=>{
  ctx.bgTarget_({book:'finance',tab:'Операції',spreadsheetId:'evil'},true);
  assert.equal(opened.at(-1),'PRIVATE_ORIGINAL_FINANCE_ID');
});
test('cannot edit calculated dashboard',()=>fails(
  ()=>ctx.bgTarget_({book:'finance',tab:'Панель'},true),'CALCULATED_TAB_READ_ONLY'));
test('cannot edit calculated payroll',()=>fails(
  ()=>ctx.bgTarget_({book:'hours',tab:'Розрахунок'},true),'CALCULATED_TAB_READ_ONLY'));
test('invalid tab rejected',()=>fails(
  ()=>ctx.bgTarget_({book:'hours',tab:'Fake'},false),'INVALID_TAB'));
// Other tests assert role permissions; admin PIN gate is exercised in admin-pin-tests.js.
ctx.bgAdminSessionValid_=()=>true;
ctx.bgVerify_=idToken=>({email:idToken==='owner'
  ?'biuro.budowa.group@gmail.com'
  :idToken==='admin'?'admin@example.com':'stranger@example.com'});
ctx.bgHistory_=()=>[['AUDIT_TEST_ROW']];
const call=req=>JSON.parse(ctx.doPost({postData:{contents:JSON.stringify({environment:"production",...req})}}).text);
test('legacy and TEST requests rejected before authentication or sheet access',()=>{
  const before=opened.length;
  for(const environment of [undefined,'test','TEST','live']) {
    const r=JSON.parse(ctx.doPost({postData:{contents:JSON.stringify({idToken:'owner',action:'health',environment})}}).text);
    assert.equal(r.error,'ENVIRONMENT_MISMATCH');
  }
  assert.equal(opened.length,before);
});
test('prototype keys cannot select an arbitrary tab',()=>fails(()=>ctx.bgTarget_({book:'finance',tab:'constructor'},false),'INVALID_TAB'));
const originalTarget=ctx.bgTarget_;
// Stage A: v0.5 must preserve read-only access to all nine tabs without
// invoking any mutation on the backing TEST copies.
test('all nine configured TEST tabs read as owner in read-only mode',()=>{
  const tabs = {
    hours:['Робочі години','Розрахунок','Працівники','Обʼєкти','Історія ставок'],
    finance:['Операції','Панель','Закупівельники','Довідники'],
  };
  const seen = [];
  for (const [book, names] of Object.entries(tabs)) {
    for (const tab of names) {
      const r = call({idToken:'owner',action:'read',book,tab,limit:30});
      assert.equal(r.ok,true,book + ' / ' + tab);
      assert.ok(Array.isArray(r.rows),book + ' / ' + tab);
      seen.push(book+':'+tab);
    }
  }
  assert.equal(seen.length,9);
});
test('authenticated admins can read all nine tabs while writes are disabled',()=>{
  const tabs = {
    hours:['Робочі години','Розрахунок','Працівники','Обʼєкти','Історія ставок'],
    finance:['Операції','Панель','Закупівельники','Довідники'],
  };
  for (const [book, names] of Object.entries(tabs)) {
    for (const tab of names) {
      const r = call({idToken:'admin',action:'read',book,tab});
      assert.equal(r.ok,true,book + ' / ' + tab);
      assert.equal(call({idToken:'stranger',action:'read',book,tab}).error,
        'FORBIDDEN',book + ' / ' + tab);
    }
  }
});
test('last meaningful data row survives blank gaps',()=>{
  const sheet={
    getLastRow:()=>8,
    getRange:()=>({getDisplayValues:()=>[
      ['A'], [''], [''], ['B'], [''], 
    ]}),
  };
  ctx.bgTarget_=()=>({sheet,cfg:{start:4,key:0},
    book:'finance',tab:'Операції'});
  assert.equal(ctx.bgLastDataRow_({book:'finance',tab:'Операції'}),7);
  ctx.bgTarget_=()=>({
    sheet:{
      getLastRow:()=>7,
      getRange:()=>({getDisplayValues:()=>[
        ['Категорія',''],['',''],['','Обʼєкт'],['',''],
      ]}),
    },
    cfg:{start:4},book:'finance',tab:'Довідники',
  });
  assert.equal(ctx.bgLastDataRow_({book:'finance',tab:'Довідники'}),6);
  ctx.bgTarget_=originalTarget;
});
test('missing write property fails closed, including UPDATE',()=>{
  delete props.ENABLE_LIVE_WRITES;
  props.ENABLE_TEST_WRITES='true';
  assert.equal(call({idToken:'owner',action:'health'}).capabilities.write,false);
  assert.equal(call({idToken:'owner',action:'create'}).error,'LIVE_WRITES_DISABLED');
  assert.equal(call({idToken:'owner',action:'update'}).error,'LIVE_WRITES_DISABLED');
  props.ENABLE_LIVE_WRITES='false';
});
test('read-only deployment flag rejects both create and update',()=>{
  assert.equal(call({idToken:'owner',action:'create'}).error,'LIVE_WRITES_DISABLED');
  assert.equal(call({idToken:'owner',action:'update'}).error,'LIVE_WRITES_DISABLED');
  assert.equal(call({idToken:'admin',action:'create'}).error,'LIVE_WRITES_DISABLED');
  assert.equal(call({idToken:'admin',action:'update'}).error,'LIVE_WRITES_DISABLED');
});
test('owner write flag defaults off',()=>{
  const r=call({idToken:'owner',action:'health'});
  assert.equal(r.ok,true);assert.equal(r.capabilities.write,false);assert.equal(r.capabilities.openWorkHours,false);
  assert.equal(r.version,'1.0');
  assert.equal(r.dataSource,'BG Production Android API');
  assert.equal(r.environment,'production');
});
test('owner write rejected when off',()=>{
  assert.equal(call({idToken:'owner',action:'create'}).error,'LIVE_WRITES_DISABLED');
});
test('only owner may read the audit history',()=>{
  const owner = call({idToken:'owner',action:'history',book:'finance',tab:'Операції'});
  assert.equal(owner.ok,true);
  assert.equal(owner.entries[0][0],'AUDIT_TEST_ROW');
  assert.equal(
    call({idToken:'admin',action:'history',book:'finance',tab:'Операції'}).error,
    'FORBIDDEN');
  assert.equal(
    call({idToken:'stranger',action:'history',book:'finance',tab:'Операції'}).error,
    'FORBIDDEN');
});
test('authenticated admin may create and update when TEST flag is enabled',()=>{
  props.ENABLE_LIVE_WRITES='true';
  const r=call({idToken:'admin',action:'health'});
  assert.equal(r.role,'admin');assert.equal(r.capabilities.write,true);
  const old=ctx.bgWrite_;
  ctx.bgWrite_=(req,email,role)=>({ok:true,actor:email,role,action:req.action});
  for (const action of ['create','update']) {
    const result=call({idToken:'admin',action,actor:'forged-user',role:'owner'});
    assert.equal(result.ok,true);
    assert.equal(result.actor,'admin@example.com');
    assert.equal(result.role,'admin');
    assert.equal(result.action,action);
  }
  ctx.bgWrite_=old;
});
test('write flag never grants access without a valid PIN session',()=>{
  ctx.bgAdminSessionValid_=()=>false;
  assert.equal(call({idToken:'admin',action:'health'}).capabilities.write,false);
  for (const action of ['create','update']) {
    assert.equal(call({idToken:'admin',action}).error,'ADMIN_PIN_REQUIRED');
  }
  ctx.bgAdminSessionValid_=()=>true;
});
test('third administrator is allowed; invalid duplicate list fails closed',()=>{
  props.READ_ONLY_ADMINS='admin@example.com,other@example.com,third@example.com';
  assert.equal(ctx.bgRole_('third@example.com'),'admin');
  props.READ_ONLY_ADMINS='admin@example.com,other@example.com,admin@example.com';
  assert.equal(ctx.bgRole_('admin@example.com'),'none');
  assert.equal(ctx.bgRole_('biuro.budowa.group@gmail.com'),'owner');
  props.READ_ONLY_ADMINS='admin@example.com,other@example.com';
});
test('owner-only detailed history, even when admin has write rights',()=>{
  ctx.bgHistoryEvents_=()=>({events:[{status:'DONE'}],nextBeforeRow:null});
  assert.equal(call({idToken:'owner',action:'history',includeDetails:true}).events[0].status,'DONE');
  assert.equal(call({idToken:'admin',action:'history',includeDetails:true}).error,'FORBIDDEN');
});
test('owner can enable write',()=>{
  assert.equal(call({idToken:'owner',action:'health'}).capabilities.write,true);
  assert.equal(call({idToken:'owner',action:'health'}).capabilities.openWorkHours,true);
});
test('outsider denied',()=>{
  assert.equal(call({idToken:'stranger',action:'health'}).error,'FORBIDDEN');
});
test('health identifies both fixed simulated production workbook IDs',()=>{
  const r=call({idToken:'owner',action:'health'});
  assert.equal(r.liveBooks?.hours,'PRIVATE_ORIGINAL_HOURS_ID');
  assert.equal(r.liveBooks?.finance,'PRIVATE_ORIGINAL_FINANCE_ID');
});
console.log('Backend tests passed: '+count);


// Performance contract: the new client can use one authenticated round trip.
test('bulk read advertises 500 rows while legacy requests remain capped at 100',()=>{
  assert.equal(call({idToken:'owner',action:'health'}).capabilities.maxReadRows,500);
  assert.equal(call({idToken:'owner',action:'read',book:'hours',tab:'Робочі години',limit:101}).error,'INVALID_PAGE');
  assert.equal(call({idToken:'owner',action:'read',book:'hours',tab:'Робочі години',limit:500,bulkRead:true}).ok,true);
  assert.equal(call({idToken:'owner',action:'read',book:'hours',tab:'Робочі години',limit:501,bulkRead:true}).error,'INVALID_PAGE');
});
test('one bulk read includes health and employee styles only for authorized hours reads',()=>{
  const old=ctx.bgFormattedRead_; const seen=[];
  ctx.bgFormattedRead_=req=>{seen.push(req.tab);return {rows:[['example']],cellStyles:[[['#FFFFFF','#000000']]]};};
  const req={idToken:'owner',action:'read',book:'hours',tab:'Робочі години',limit:500,bulkRead:true,includeHealth:true,includeEmployees:true,includeCellStyles:true};
  const result=call(req);
  assert.equal(result.ok,true);assert.equal(result.health.role,'owner');assert.equal(result.health.capabilities.maxReadRows,500);
  assert.deepEqual(result.employeePage.rows,[['example']]);assert.deepEqual(seen,['Робочі години','Працівники']);
  assert.equal(call({...req,idToken:'stranger'}).error,'FORBIDDEN');
  ctx.bgAdminSessionValid_=()=>false;
  assert.equal(call({...req,idToken:'admin'}).error,'ADMIN_PIN_REQUIRED');
  ctx.bgAdminSessionValid_=()=>true;ctx.bgFormattedRead_=old;
});

