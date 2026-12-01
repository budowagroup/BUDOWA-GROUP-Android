'use strict';
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const ctx={};
vm.createContext(ctx);
vm.runInContext(fs.readFileSync(__dirname+'/Code.gs','utf8'),ctx);
const payload={
 properties:{spreadsheetTheme:{themeColors:[{colorType:'TEXT',color:{rgbColor:{red:0.1}}}]}},
 sheets:[{data:[{startRow:3,rowData:[
  {values:[{formattedValue:'A',effectiveFormat:{backgroundColorStyle:{rgbColor:{red:1,green:0.6}},textFormat:{foregroundColorStyle:{themeColor:'TEXT'}}}},{formattedValue:'10',effectiveFormat:{backgroundColor:{green:1}}}]},
  {values:[{formattedValue:'B'}]}
 ]}]}]
};
let result=ctx.bgFormattedPage_(payload,4,2,3);
assert.deepEqual(JSON.parse(JSON.stringify(result.rows)),[['A','10',''],['B','','']]);
assert.deepEqual(JSON.parse(JSON.stringify(result.cellStyles)),[
 [['#FF9900','#1A0000'],['#00FF00','#000000'],['#FFFFFF','#000000']],
 [['#FFFFFF','#000000'],['#FFFFFF','#000000'],['#FFFFFF','#000000']]
]);
assert.throws(()=>ctx.bgFormattedPage_({sheets:[]},4,2,3),/INVALID_FORMAT_PAGE/);
console.log('PASS exact effective formats, theme resolution, blank cell alignment and invalid response guard');
ctx.bgTarget_=()=>({tab:'Робочі години',book:'hours',cfg:{start:4,width:3},sheet:{getMaxRows:()=>10}});
ctx.ScriptApp={getOAuthToken:()=> 'mock-test-token'};
ctx.UrlFetchApp={fetch:(url,options)=>{
  assert.match(url,/^https:\/\/sheets.googleapis.com\/v4\/spreadsheets\//);
  assert.ok(url.includes(ctx.BG_LIVE.ids.hours));
  assert.ok(decodeURIComponent(url).includes("'Робочі години'!A4:C5"));
  assert.equal(options.headers.Authorization,'Bearer mock-test-token');
  assert.equal(options.followRedirects,false);
  return {getResponseCode:()=>200,getContentText:()=>JSON.stringify(payload)};
}};
const formatted=ctx.bgFormattedRead_({book:'hours',tab:'Робочі години',start:4,limit:2,spreadsheetId:'not-allowed'});
assert.equal(formatted.rows.length,2);
assert.equal(formatted.cellStyles[0][0][0],'#FF9900');
assert.throws(()=>ctx.bgFormattedRead_({start:3,limit:2}),/INVALID_PAGE/);
console.log('PASS bounded mock production effective format read and paging');

ctx.bgTarget_=()=>({tab:'Робочі години',book:'hours',cfg:{start:4,width:3},sheet:{getMaxRows:()=>600}});
ctx.UrlFetchApp={fetch:(url)=> {
  assert.ok(decodeURIComponent(url).includes("'Робочі години'!A4:C503"));
  const grid={sheets:[{data:[{startRow:3,rowData:Array.from({length:500},(_,i)=>({values:[{formattedValue:i===499?'new row':''}]}))}]}]};
  return {getResponseCode:()=>200,getContentText:()=>JSON.stringify(grid)};
}};
const bulkPage=ctx.bgFormattedRead_({book:'hours',tab:'Робочі години',start:4,limit:500,bulkRead:true});
assert.equal(bulkPage.rows.length,500);
assert.equal(bulkPage.rows[499][0],'new row');
assert.equal(bulkPage.cellStyles.length,500);
assert.throws(()=>ctx.bgFormattedRead_({start:4,limit:501,bulkRead:true}),/INVALID_PAGE/);
assert.throws(()=>ctx.bgFormattedRead_({start:4,limit:101}),/INVALID_PAGE/);
console.log('PASS 500 effective-format rows, physical alignment and legacy limits');
