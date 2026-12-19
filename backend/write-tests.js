'use strict';
const fs=require('node:fs');
const vm=require('node:vm');
const assert=require('node:assert/strict');
const crypto=require('node:crypto');
const code=fs.readFileSync(__dirname+'/Code.gs','utf8');
const files={};

function sheet(name,maxRows=15){
  const data={};
  let failOnce=null;
  const key=(row,col)=>row+':'+col;
  const cell=(row,col)=>data[key(row,col)]??=({value:'',format:'General',formula:''});
  const self={
    name, data, cell,
    getMaxRows:()=>maxRows,
    getLastRow:()=>Object.keys(data).reduce((m,k)=>{
      const [r]=k.split(':').map(Number);
      const x=data[k];
      return x.value!==''||x.formula ? Math.max(m,r) : m;
    },0),
    appendRow:values=>{
      const row=self.getLastRow()+1;
      values.forEach((v,i)=>cell(row,i+1).value=v);
    },
    hideSheet:()=>{},
    setFailOnce:(row,col)=>{failOnce=key(row,col);},
    getRange(row,col,numRows=1,numCols=1){
      if(typeof row==='string'){
        const m=/^([A-Z])(\d+):([A-Z])(\d+)$/.exec(row);
        if(!m)throw new Error('Unsupported mock A1 range '+row);
        row=Number(m[2]);col=m[1].charCodeAt(0)-64;
        numRows=Number(m[4])-row+1;numCols=m[3].charCodeAt(0)-64-col+1;
      }
      const range={
        getDataValidation:()=>name==='Робочі години'&&row===4&&[11,13].includes(col)
          ? {getCriteriaType:()=> 'VALUE_IN_LIST',
             getCriteriaValues:()=>[['СЕРПЕНЬ 2026','ВЕРЕСЕНЬ 2026','ЖОВТЕНЬ 2026','ЛИСТОПАД 2026','ГРУДЕНЬ 2026']]} : null,
        getValue:()=>cell(row,col).value,
        getDisplayValue:()=>String(cell(row,col).value),
        getFormula:()=>cell(row,col).formula,
        getNumberFormat:()=>cell(row,col).format,
        setValue(value){
          if(failOnce===key(row,col)){failOnce=null;throw new Error('SIMULATED_DISCONNECT');}
          cell(row,col).value=value;return range;
        },
        setNumberFormat(fmt){cell(row,col).format=fmt;return range;},
        getDisplayValues:()=>Array.from({length:numRows},(_,ri)=>
          Array.from({length:numCols},(_,ci)=>String(cell(row+ri,col+ci).value))),
        getValues:()=>Array.from({length:numRows},(_,ri)=>
          Array.from({length:numCols},(_,ci)=>cell(row+ri,col+ci).value)),
        setValues:values=>{
          values.forEach((arr,ri)=>arr.forEach((v,ci)=>{cell(row+ri,col+ci).value=v;}));
          return range;
        },
        createTextFinder:search=>({
          matchEntireCell(){return this;},
          findNext(){
            for(let r=row;r<row+numRows;r++){
              if(String(cell(r,col).value)===search)return {getRow:()=>r};
            }
            return null;
          }
        })
      };
      return range;
    }
  };
  return self;
}
const finance=sheet('Операції');
const buyer=sheet('Закупівельники');
const hours=sheet('Робочі години');
const payroll=sheet('Працівники');
const workerHeaders=['Працівник','Посада','Ставка netto/год','Активний','Примітка','Активні працівники'];
workerHeaders.forEach((v,i)=>payroll.cell(3,i+1).value=v);
payroll.getMaxColumns=()=>6;
const projects=sheet('Обʼєкти');
const directories=sheet('Довідники');
buyer.cell(4,1).value='Ігор';
finance.cell(4,2).value='19.11.2026';
finance.cell(4,3).value='Ігор';
finance.cell(4,4).value=20;
finance.cell(4,5).value='Витрати';
finance.cell(4,6).value='Original note';
payroll.cell(4,1).value='Test Employee';
payroll.cell(4,3).formula='=CALCULATE()';
payroll.cell(4,6).value='Test Employee';
payroll.cell(5,1).value='Inactive Employee';
projects.cell(4,1).value='Test project';
projects.cell(4,5).value='Test project';
projects.cell(5,1).value='Inactive project';
directories.cell(4,1).value='Test category';
directories.cell(4,2).value='Test project';
const workbooks={
  'PRIVATE_ORIGINAL_FINANCE_ID':{
    sheets:{'Операції':finance,'Закупівельники':buyer,'Довідники':directories},
  },
  'PRIVATE_ORIGINAL_HOURS_ID':{
    sheets:{'Робочі години':hours,'Працівники':payroll,'Обʼєкти':projects},
  },
};
for (const wb of Object.values(workbooks)){
  wb.getSheetByName=name=>wb.sheets[name]||null;
  wb.insertSheet=name=>wb.sheets[name]=sheet(name);
  wb.getSpreadsheetTimeZone=()=> 'Europe/Warsaw';
}
const ctx={
  Date,JSON,Number,Object,String,Array,Error,RegExp,Math,
  SpreadsheetApp:{openById:id=>workbooks[id],flush:()=>{},DataValidationCriteria:{VALUE_IN_LIST:'VALUE_IN_LIST'}},
  LockService:{getScriptLock:()=>({tryLock:()=>true,releaseLock:()=>{}})},
  Utilities:{
    DigestAlgorithm:{SHA_256:'sha256'},
    computeDigest:(algorithm,value)=>crypto.createHash(algorithm).update(value).digest(),
    base64EncodeWebSafe:bytes=>Buffer.from(bytes).toString('base64url'),
    parseDate:iso=>new Date(iso+'T00:00:00Z'),
    formatDate:date=>date.toISOString().slice(0,10),
  },
};
vm.createContext(ctx);
vm.runInContext(code,ctx,{filename:'Code.gs'});
// Exercise real reference validation as well as the write protocol.
let count=0;
function test(name,fn){fn();console.log('PASS '+name);count++;}
function error(fn,message){assert.throws(fn,e=>e.message===message,message);}
function financeValues(overrides={}){
  return {'1':'2026-11-20','2':'Ігор','3':'125.50','4':'Витрати',
    '5':'TEST transaction','6':'','7':'','8':'',...overrides};
}
const create={action:'create',book:'finance',tab:'Операції',
  values:financeValues(),requestId:'writeTestCreate0001'};
test('create adds one TEST operation without modifying previous row',()=>{
  const r=ctx.bgWrite_(create,'owner@example.com','owner');
  assert.equal(r.rowNumber,5);
  assert.equal(finance.cell(5,2).value.toISOString().slice(0,10),'2026-11-20');
  assert.equal(finance.cell(5,2).format,'dd.MM.yyyy');
  assert.equal(finance.cell(5,4).value,125.5);
  assert.equal(finance.cell(4,6).value,'Original note');
});
test('idempotent request does not create duplicate',()=>{
  const r=ctx.bgWrite_(create,'owner@example.com','owner');
  assert.equal(r.rowNumber,5);
  assert.equal(finance.cell(6,2).value,'');
});
function expected(row){
  const result={};
  for(const idx of [1,2,3,4,5,6,7,8])
    result[String(idx)]=String(finance.cell(row,idx+1).value);
  return result;
}
test('edit updates existing record in place',()=>{
  const req={action:'update',book:'finance',tab:'Операції',rowNumber:5,
    expected:expected(5),values:financeValues({'5':'Edited note'}),
    requestId:'writeTestUpdate0002'};
  const r=ctx.bgWrite_(req,'admin@example.com','admin');
  assert.equal(r.rowNumber,5);
  assert.equal(finance.cell(5,6).value,'Edited note');
});
test('stale edits are rejected without mutation',()=>{
  const req={action:'update',book:'finance',tab:'Операції',rowNumber:5,
    expected:{...expected(5),'5':'Old note'},
    values:financeValues({'5':'Overwrite'}),
    requestId:'writeTestConflict03'};
  error(()=>ctx.bgWrite_(req,'owner@example.com'),'EDIT_CONFLICT_REFRESH');
  assert.equal(finance.cell(5,6).value,'Edited note');
});
test('invalid formula input never reaches a cell',()=>{
  const req={...create,requestId:'writeTestFormula004',
    values:financeValues({'5':'=IMPORTXML()'})};
  error(()=>ctx.bgWrite_(req,'owner@example.com'),'FORMULA_INPUT_FORBIDDEN');
  assert.equal(finance.cell(6,2).value,'');
});
test('preflight detects nonempty destination even with blank key',()=>{
  finance.cell(6,6).value='leftover';
  const req={...create,requestId:'writeTestOccupied05'};
  error(()=>ctx.bgWrite_(req,'owner@example.com'),'CREATE_TARGET_NOT_EMPTY');
  assert.equal(finance.cell(6,6).value,'leftover');
  finance.cell(6,6).value='';
});
test('partial writes are rolled back and logged',()=>{
  finance.setFailOnce(6,4);
  const req={...create,requestId:'writeTestRollback06'};
  error(()=>ctx.bgWrite_(req,'owner@example.com'),'WRITE_FAILED_ROLLED_BACK');
  assert.equal(finance.cell(6,2).value,'');
  assert.equal(finance.cell(6,3).value,'');
  assert.equal(finance.cell(6,4).value,'');
  const audit=workbooks['PRIVATE_ORIGINAL_FINANCE_ID']
    .getSheetByName('_BG_APP_AUDIT');
  const last=audit.getLastRow();
  assert.equal(audit.cell(last,3).value,'ROLLED_BACK');
});
test('creating worker hours fails if calculated formulas were not prepared',()=>{
  const req={action:'create',book:'hours',tab:'Робочі години',requestId:'writeTestMissingFormula07',
    values:{'0':'2026-11-20','1':'Test Employee','2':'Test project',
      '3':'08:00','4':'17:00','5':'0.5','9':'0','10':'','11':'0','12':'','14':''}};
  error(()=>ctx.bgWrite_(req,'owner@example.com'),'MISSING_FORMULA_ROW');
  assert.equal(hours.cell(4,1).value,'');
});
test('renaming worker is blocked to protect dependent formulas',()=>{
  const req={action:'update',book:'hours',tab:'Працівники',rowNumber:4,
    requestId:'writeTestRenameBlock08',
    expected:{'0':'Test Employee','1':'','3':'','4':''},
    values:{'0':'New Name','1':'','3':'Так','4':''}};
  error(()=>ctx.bgWrite_(req,'owner@example.com'),'RENAME_REQUIRES_MIGRATION');
  assert.equal(payroll.cell(4,1).value,'Test Employee');
});
function hoursValues(overrides={}){
  return {'0':'2026-11-25','1':'Test Employee','2':'Test project',
    '3':'08:00','4':'17:00','5':'0.5','9':'10','10':'ЛИСТОПАД 2026',
    '11':'0','12':'','14':'TEST hours',...overrides};
}
const hoursCreate={action:'create',book:'hours',tab:'Робочі години',
  requestId:'writeTestHoursCreate09',values:hoursValues()};
test('inactive worker and project rejected before mutation',()=>{
  error(()=>ctx.bgWrite_({...hoursCreate,values:hoursValues({'1':'Inactive Employee'})},'owner@example.com'),'EMPLOYEE_NOT_FOUND');
  error(()=>ctx.bgWrite_({...hoursCreate,values:hoursValues({'2':'Inactive project'})},'owner@example.com'),'PROJECT_NOT_FOUND');
  assert.equal(hours.cell(4,1).value,'');
});
test('payment month is required and restricted to sheet validation',()=>{
  error(()=>ctx.bgWrite_({...hoursCreate,values:hoursValues({'10':''})},'owner@example.com'),'INVALID_PAYMENT_MONTH');
  error(()=>ctx.bgWrite_({...hoursCreate,values:hoursValues({'10':'INVALID'})},'owner@example.com'),'INVALID_PAYMENT_MONTH');
  assert.equal(hours.cell(4,1).value,'');
});
test('finance category and project must be real reference values',()=>{
  error(()=>ctx.bgWrite_({...create,requestId:'writeTestInvalidCat10',values:financeValues({'6':'INVALID'})},'owner@example.com'),'CATEGORY_NOT_FOUND');
  error(()=>ctx.bgWrite_({...create,requestId:'writeTestInvalidProject11',values:financeValues({'7':'INVALID'})},'owner@example.com'),'PROJECT_NOT_FOUND');
  assert.equal(finance.cell(6,2).value,'');
});
test('create work-hours record preserves prepared calculation formulas',()=>{
  for(const col of [7,8,9,14]) hours.cell(4,col).formula='=CALCULATE_'+col+'()';
  const result=ctx.bgWrite_(hoursCreate,'owner@example.com');
  assert.equal(result.rowNumber,4);
  assert.equal(hours.cell(4,2).value,'Test Employee');
  assert.equal(hours.cell(4,3).value,'Test project');
  assert.equal(hours.cell(4,4).value,8/24);
  assert.equal(hours.cell(4,5).value,17/24);
  assert.equal(hours.cell(4,6).value,0.5);
  assert.equal(hours.cell(4,11).value,'ЛИСТОПАД 2026');
  for(const col of [7,8,9,14]) assert.equal(hours.cell(4,col).formula,'=CALCULATE_'+col+'()');
});
test('edit work-hours record in place without duplicate or formula replacement',()=>{
  const expected={};
  for(const col of [0,1,2,3,4,5,9,10,11,12,14]) expected[col]=String(hours.cell(4,col+1).value);
  const result=ctx.bgWrite_({action:'update',book:'hours',tab:'Робочі години',
    rowNumber:4,expected,requestId:'writeTestHoursUpdate12',
    values:hoursValues({'4':'18:00','14':'TEST edited hours'})},'owner@example.com');
  assert.equal(result.rowNumber,4);
  assert.equal(hours.cell(4,5).value,18/24);
  assert.equal(hours.cell(4,15).value,'TEST edited hours');
  assert.equal(hours.cell(5,1).value,'');
  for(const col of [7,8,9,14]) assert.equal(hours.cell(4,col).formula,'=CALCULATE_'+col+'()');
});
test('audit records actor, role, time, target, and before/after values',()=>{
  const page=ctx.bgHistoryEvents_({book:'finance',tab:'Операції'});
  const edited=page.events.find(r=>r.action==='update'&&r.status==='DONE');
  assert.equal(edited.actor,'admin@example.com');
  assert.equal(edited.role,'admin');
  assert.equal(edited.target,'finance:Операції');
  assert.equal(edited.rowNumber,5);
  assert.ok(!isNaN(Date.parse(edited.time)));
  assert.equal(edited.changes.length,1);
  assert.equal(edited.changes[0].field,'Опис');
  assert.equal(edited.changes[0].before,'TEST transaction');
  assert.equal(edited.changes[0].after,'Edited note');
  const created=page.events.find(r=>r.action==='create'&&r.status==='DONE');
  assert.equal(created.actor,'owner@example.com');
  assert.equal(created.role,'owner');
  assert.ok(created.changes.some(c=>c.field==='Сума'&&c.after==='125.5'));
  assert.equal(page.nextBeforeRow,null);
});
test('an admin cannot replay another actor request ID',()=>{
  error(()=>ctx.bgWrite_(create,'admin@example.com','admin'),'REQUEST_ID_CONFLICT');
  assert.equal(finance.cell(6,2).value,'');
});
test('legacy audit schema extension preserves older records',()=>{
  const audit=workbooks['PRIVATE_ORIGINAL_FINANCE_ID'].getSheetByName('_BG_APP_AUDIT');
  audit.cell(1,9).value='';audit.cell(1,10).value='';
  const firstId=audit.cell(2,1).value;
  ctx.bgAudit_(ctx.bgTarget_({book:'finance',tab:'Операції'},true));
  assert.equal(audit.cell(1,9).value,'role');
  assert.equal(audit.cell(1,10).value,'changes');
  assert.equal(audit.cell(2,1).value,firstId);
});
test('history pagination preserves all rows and old detail-less entries',()=>{
  const audit=workbooks['PRIVATE_ORIGINAL_FINANCE_ID'].getSheetByName('_BG_APP_AUDIT');
  for(let i=0;i<51;i++) audit.appendRow(['legacy-'+i,new Date(), 'DONE','legacy@example.test','create','finance:Операції',7,'']);
  const first=ctx.bgHistoryEvents_({book:'finance',tab:'Операції'});
  assert.equal(first.events.length,50);
  assert.equal(first.events[0].hasDetails,false);
  assert.ok(first.nextBeforeRow>2);
  const second=ctx.bgHistoryEvents_({book:'finance',tab:'Операції',beforeRow:first.nextBeforeRow});
  assert.ok(second.events.length>0);
  assert.equal(second.nextBeforeRow,null);
  const seen=new Set([...first.events,...second.events].map(row=>row.requestId));
  assert.equal(seen.size,audit.getLastRow()-1);
});
test('a reused request ID must reject changed values, not silently report prior success',()=>{
  error(()=>ctx.bgWrite_({...create,values:financeValues({'5':'Different retry'})},'owner@example.com','owner'),'REQUEST_ID_CONFLICT');
  assert.equal(finance.cell(5,6).value,'Edited note');
});
test('existing historical work record may retain an inactive worker and project',()=>{
  hours.cell(4,2).value='Inactive Employee';
  hours.cell(4,3).value='Inactive project';
  const expected={};
  for(const col of [0,1,2,3,4,5,9,10,11,12,14]) expected[col]=String(hours.cell(4,col+1).value);
  const result=ctx.bgWrite_({action:'update',book:'hours',tab:'Робочі години',rowNumber:4,
    requestId:'historicalEdit00001',expected,values:hoursValues({'1':'Inactive Employee','2':'Inactive project','14':'Historical corrected'})},'admin@example.com','admin');
  assert.equal(result.rowNumber,4);
  assert.equal(hours.cell(4,15).value,'Historical corrected');
});
test('new entries cannot exceed the dropdown range even if physical sheet is larger',()=>{
  const bounded=sheet('Bounded',10);
  bounded.cell(4,1).value='Existing';
  bounded.cell(5,1).value='Existing 2';
  error(()=>ctx.bgFirstEmpty_(bounded,4,0,5),'SHEET_FULL');
});
test('an eighth active project cannot disappear from the seven-row dashboard',()=>{
  for(let row=4;row<=10;row++) projects.cell(row,3).value='Так';
  const target=ctx.bgTarget_({book:'hours',tab:'Обʼєкти'},true);
  error(()=>ctx.bgValidateRefs_(target,{'0':'Eighth project','1':'','2':'Так','3':''},null),'DASHBOARD_CAPACITY');
});
test('historical update never re-writes an unchanged reference with strict validation',()=>{
  hours.setFailOnce(4,2); // an inactive employee would now fail strict Sheet validation
  const expected={};
  for(const col of [0,1,2,3,4,5,9,10,11,12,14]) expected[col]=String(hours.cell(4,col+1).value);
  const result=ctx.bgWrite_({action:'update',book:'hours',tab:'Робочі години',rowNumber:4,
    requestId:'historicalStrict0002',expected,values:hoursValues({'1':'Inactive Employee','2':'Inactive project','14':'Strict historical edit'})},'admin@example.com','admin');
  assert.equal(result.rowNumber,4);
  assert.equal(hours.cell(4,15).value,'Strict historical edit');
});
test('start, optional break and finish are three audited writes to the same mock row',()=>{
  const row=5;
  for(const col of [7,8,9,14]) hours.cell(row,col).formula='=CALCULATE_'+col+'()';
  const base={'0':'2026-11-30','3':'07:30','4':'','5':'','9':'','10':'','11':'','12':'','14':'TEST staged shift'};
  const request={...hoursCreate,values:hoursValues(base),requestId:'stagedShiftStart0001'};
  const created=ctx.bgWrite_(request,'owner@example.com','owner');
  assert.equal(created.rowNumber,row);
  assert.equal(hours.cell(row,4).value,450/1440);
  assert.equal(hours.cell(row,5).value,'');
  assert.equal(hours.cell(row,6).value,'');
  const expected=()=>Object.fromEntries([0,1,2,3,4,5,9,10,11,12,14].map(col=>[String(col),String(hours.cell(row,col+1).value)]));
  const update=(id,overrides)=>ctx.bgWrite_({...request,action:'update',rowNumber:row,requestId:id,expected:expected(),values:hoursValues({...base,...overrides})},'admin@example.com','admin');
  assert.equal(update('stagedShiftBreak0002',{'5':'0.5'}).rowNumber,row);
  assert.equal(hours.cell(row,5).value,'');
  assert.equal(hours.cell(row,6).value,0.5);
  assert.equal(update('stagedShiftFinish0003',{'5':'0.5','4':'16:00'}).rowNumber,row);
  assert.equal(hours.cell(row,5).value,16/24);
  assert.equal(hours.cell(row+1,1).value,'');
  for(const col of [7,8,9,14]) assert.equal(hours.cell(row,col).formula,'=CALCULATE_'+col+'()');
  const events=ctx.bgHistoryEvents_({book:'hours',tab:'Робочі години'}).events.filter(e=>e.rowNumber===row);
  assert.equal(events.length,3);
  assert.deepEqual(Array.from(events,e=>e.action),['update','update','create']);
  assert.ok(events.every(e=>e.status==='DONE'&&e.actor&&e.time));
});
test('staged shifts still require start, reject invalid end and unrealistic breaks',()=>{
  for(const [values,code] of [
    [{'3':'','4':''},'REQUIRED_FIELD'],
    [{'4':'25:00'},'INVALID_TIME'],
    [{'4':'08:00'},'INVALID_HOURS'],
    [{'4':'08:30','5':'0.5'},'INVALID_BREAK'],
    [{'4':'','5':'24'},'INVALID_BREAK'],
    [{'4':'','5':'-1'},'INVALID_NUMBER'],
  ]) error(()=>ctx.bgWrite_({...hoursCreate,requestId:'stagedShiftInvalid01',values:hoursValues(values)},'owner@example.com','owner'),code);
});

test('work-hours capacity follows expanded physical rows instead of old 503 cap',()=>{
  const cfg=ctx.BG_LIVE.tabs.hours['Робочі години'];
  assert.equal(cfg.lastWritableRow,undefined);
  const expanded=sheet('Робочі години',703);
  for(let row=4;row<=528;row++) expanded.cell(row,1).value='occupied';
  assert.equal(ctx.bgFirstEmpty_(expanded,cfg.start,cfg.key,cfg.lastWritableRow),529);
  for(let row=529;row<=703;row++) expanded.cell(row,1).value='occupied';
  error(()=>ctx.bgFirstEmpty_(expanded,cfg.start,cfg.key,cfg.lastWritableRow),'SHEET_FULL');
  assert.equal(ctx.BG_LIVE.tabs.finance['Операції'].lastWritableRow,5006);
});


// Regression: the real production sheet inserted 'Контакти' at column C.
test('worker read retains the APK contract after a contact column is inserted',()=>{
  payroll.getMaxColumns=()=>7;
  ['Працівник','Посада','Контакти','Ставка netto/год','Активний','Примітка','Активні працівники']
    .forEach((v,i)=>payroll.cell(3,i+1).value=v);
  ['Test Employee','Builder','private contact','35,00 zł','Так','','Test Employee']
    .forEach((v,i)=>payroll.cell(4,i+1).value=v);
  payroll.cell(4,3).formula='';
  payroll.cell(4,4).formula='=CALCULATE()';
  ['Inactive Employee','Builder','','30,00 zł','Ні','Звільнений 02.12.2026','']
    .forEach((v,i)=>payroll.cell(5,i+1).value=v);
  const rows=ctx.bgRead_({book:'hours',tab:'Працівники',start:4,limit:2});
  assert.deepEqual(JSON.parse(JSON.stringify(rows)),[
    ['Test Employee','Builder','35,00 zł','Так','','Test Employee'],
    ['Inactive Employee','Builder','30,00 zł','Ні','Звільнений 02.12.2026','']
  ]);
});
test('new hours validate active names, never dismissal notes',()=>{
  const target=ctx.bgTarget_({book:'hours',tab:'Робочі години'},true);
  ctx.bgValidateRefs_(target,hoursValues(),null);
  for(const name of ['Inactive Employee','Звільнений 02.12.2026'])
    error(()=>ctx.bgValidateRefs_(target,hoursValues({'1':name}),null),'EMPLOYEE_NOT_FOUND');
});
test('formatted worker page preserves matching cell styles and logical columns',()=>{
  ctx.ScriptApp={getOAuthToken:()=> 'mock-token'};
  ctx.UrlFetchApp={fetch:url=>{
    assert.ok(decodeURIComponent(url).includes("'Працівники'!A4:G4"));
    const values=['Test Employee','Builder','private contact','35,00 zł','Так','','Test Employee']
      .map((formattedValue,i)=>({formattedValue,effectiveFormat:{backgroundColor:{red:i/10}}}));
    return {getResponseCode:()=>200,getContentText:()=>JSON.stringify({sheets:[{data:[{startRow:3,rowData:[{values}]}]}]})};
  }};
  const page=ctx.bgFormattedRead_({book:'hours',tab:'Працівники',start:4,limit:1});
  assert.deepEqual(JSON.parse(JSON.stringify(page.rows[0])),['Test Employee','Builder','35,00 zł','Так','','Test Employee']);
  assert.deepEqual(JSON.parse(JSON.stringify(page.cellStyles[0].map(x=>x[0]))),['#000000','#1A0000','#4D0000','#660000','#800000','#990000']);
});
test('worker update maps active flag and note correctly, preserving contacts and rate formula',()=>{
  const req={action:'update',book:'hours',tab:'Працівники',rowNumber:4,requestId:'shiftedWorkerUpdate001',
    expected:{'0':'Test Employee','1':'Builder','3':'Так','4':''},
    values:{'0':'Test Employee','1':'Foreman','3':'Ні','4':'Updated note'}};
  assert.equal(ctx.bgWrite_(req,'owner@example.com','owner').rowNumber,4);
  assert.equal(payroll.cell(4,2).value,'Foreman');
  assert.equal(payroll.cell(4,3).value,'private contact');
  assert.equal(payroll.cell(4,4).formula,'=CALCULATE()');
  assert.equal(payroll.cell(4,5).value,'Ні');
  assert.equal(payroll.cell(4,6).value,'Updated note');
  const log=ctx.bgHistoryEvents_({book:'hours',tab:'Працівники'}).events[0];
  assert.ok(log.changes.some(c=>c.column===5&&c.field==='Активний'&&c.after==='Ні'));
  assert.ok(log.changes.some(c=>c.column===6&&c.field==='Примітка'&&c.after==='Updated note'));
});
test('worker creation leaves contacts and both calculated columns untouched',()=>{
  payroll.cell(6,4).formula='=CALCULATE()';
  const req={action:'create',book:'hours',tab:'Працівники',requestId:'shiftedWorkerCreate001',
    values:{'0':'New Test Worker','1':'Builder','3':'Так','4':'Note'}};
  assert.equal(ctx.bgWrite_(req,'owner@example.com','owner').rowNumber,6);
  assert.equal(payroll.cell(6,1).value,'New Test Worker');
  assert.equal(payroll.cell(6,3).value,'');
  assert.equal(payroll.cell(6,4).formula,'=CALCULATE()');
  assert.equal(payroll.cell(6,5).value,'Так');
  assert.equal(payroll.cell(6,6).value,'Note');
});
test('worker rollback uses physical columns and never overwrites contacts or formulas',()=>{
  const req={action:'update',book:'hours',tab:'Працівники',rowNumber:4,requestId:'shiftedWorkerRollback01',
    expected:{'0':'Test Employee','1':'Foreman','3':'Ні','4':'Updated note'},
    values:{'0':'Test Employee','1':'Other role','3':'Так','4':'Another note'}};
  payroll.setFailOnce(4,6);
  error(()=>ctx.bgWrite_(req,'owner@example.com','owner'),'WRITE_FAILED_ROLLED_BACK');
  assert.equal(payroll.cell(4,2).value,'Foreman');
  assert.equal(payroll.cell(4,3).value,'private contact');
  assert.equal(payroll.cell(4,4).formula,'=CALCULATE()');
  assert.equal(payroll.cell(4,5).value,'Ні');
  assert.equal(payroll.cell(4,6).value,'Updated note');
});
test('worker create rejects a nameless row that already contains contacts',()=>{
  payroll.cell(7,3).value='unassigned contact';
  payroll.cell(7,4).formula='=CALCULATE()';
  const req={action:'create',book:'hours',tab:'Працівники',requestId:'orphanContactWorker01',
    values:{'0':'Unsafe Worker','1':'','3':'Так','4':''}};
  error(()=>ctx.bgWrite_(req,'owner@example.com','owner'),'CREATE_TARGET_NOT_EMPTY');
  assert.equal(payroll.cell(7,3).value,'unassigned contact');
  assert.equal(payroll.cell(7,1).value,'');
});
test('worker read and write fail closed when a required header is missing or duplicate',()=>{
  payroll.cell(3,7).value='Примітка';
  error(()=>ctx.bgRead_({book:'hours',tab:'Працівники',start:4,limit:1}),'WORKER_SCHEMA_MISMATCH');
  error(()=>ctx.bgWrite_({action:'create',book:'hours',tab:'Працівники',requestId:'badSchemaWorker01',values:{'0':'Unsafe','1':'','3':'Так','4':''}},'owner@example.com','owner'),'WORKER_SCHEMA_MISMATCH');
  assert.equal(payroll.cell(7,1).value,'');
});

console.log('Write integration tests passed: '+count);

