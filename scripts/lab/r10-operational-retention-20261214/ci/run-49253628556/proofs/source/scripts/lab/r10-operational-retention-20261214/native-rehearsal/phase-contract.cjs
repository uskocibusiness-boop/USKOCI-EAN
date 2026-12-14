'use strict';
// Exact raw SAVEPOINT image; only two reviewed ADD COLUMN version tokens may
// differ between forward/replay. Existing price nullability is an explicit DDL
// change, never a normalization exception.
const assert=require('node:assert/strict');
const {canonical,digest}=require('./catalog-projector.cjs');
const PHASES=Object.freeze(['OPERATIONAL_BASELINE812','OPERATIONAL_FORWARD850','OPERATIONAL_SAVEPOINT_RESTORED812','OPERATIONAL_FINAL850']);
const NORMALIZE_FIELDS=Object.freeze(['captured_at','transaction_read_only','normalized_sections']);
const NEW_COLUMNS=Object.freeze([
 {relation:'private.retention_jobs',name:'media_relation',typeOid:'25',offset:1},
 {relation:'private.retention_jobs',name:'media_asset_id',typeOid:'2950',offset:2}
]);
const NULLABLE=Object.freeze(['public.marketplace_responses','public.marketplace_response_versions']);
const clone=value=>JSON.parse(JSON.stringify(value));
const need=(condition,code)=>assert.ok(condition,'R10_OPERATIONAL_NATIVE_'+code);
const eq=(a,b,code)=>assert.deepEqual(a,b,'R10_OPERATIONAL_NATIVE_'+code);
function normalizeCapture(capture){
 const value=clone(capture);for(const key of NORMALIZE_FIELDS)delete value[key];return value;
}
function mapPhysical(image){
 need(Array.isArray(image),'PHYSICAL_ARRAY');
 const map=new Map();
 for(const row of image){
  eq(Object.keys(row).sort(),['attributes','relation','relnatts'],'PHYSICAL_ROW_SHAPE');
  need(typeof row.relation==='string'&&!map.has(row.relation),'PHYSICAL_RELATION_IDENTITY');
  need(Number.isInteger(row.relnatts)&&row.relnatts>=0&&Array.isArray(row.attributes),'PHYSICAL_ATTRIBUTES');
  const positions=row.attributes.map(a=>a.attnum);
  eq(positions,[...new Set(positions)].sort((a,b)=>a-b),'PHYSICAL_ATTRIBUTE_ORDER');
  map.set(row.relation,row);
 }
 return map;
}
function version(options){
 need(Array.isArray(options)&&options.length===1&&typeof options[0]==='string','NEW_COLUMN_ONLY_RESERVED_OPTION');
 const m=/^pg_attver=([1-9][0-9]{0,19})$/.exec(options[0]);
 need(Boolean(m),'NEW_COLUMN_VERSION_FORMAT');
 const n=BigInt(m[1]);need(n>0n&&n<=18446744073709551615n,'NEW_COLUMN_VERSION_RANGE');
 return m[1];
}
function lsn(decimal){const n=BigInt(decimal);return (n>>32n).toString(16).toUpperCase()+'/'+(n&4294967295n).toString(16).toUpperCase();}
function inspectForward(before,after){
 const old=mapPhysical(before),next=mapPhysical(after),pruned=clone(after),out=mapPhysical(pruned),versions={};
 eq([...next.keys()],[...old.keys()],'ORIGINAL_RELATIONS_AND_ORDER');
 need(NULLABLE.every(name=>old.has(name)),'BOTH_REVIEWED_PRICE_RELATIONS_PRESENT');
 for(const column of NEW_COLUMNS){
  const b=old.get(column.relation),a=next.get(column.relation);need(Boolean(b&&a),'NEW_COLUMN_PARENT');
  need(!b.attributes.some(x=>x.attname===column.name),'NEW_COLUMN_ABSENT_IN812');
  const matches=a.attributes.filter(x=>x.attname===column.name);eq(matches.length,1,'NEW_COLUMN_UNIQUE');
  const item=matches[0];
  eq(item.attnum,b.relnatts+column.offset,'NEW_COLUMN_POSITION');
  eq(item.atttypid,column.typeOid,'NEW_COLUMN_NATIVE_TYPE_OID_STRING');
  eq(item.attrelid,b.attributes[0].attrelid,'NEW_COLUMN_PARENT_OID');
  eq([item.attisdropped,item.attnotnull,item.atthasdef,item.atthasmissing,item.attidentity,item.attgenerated],
   [false,false,false,false,'',''],'NEW_COLUMN_FLAGS');
  versions[column.relation+'.'+column.name]=version(item.attoptions);
 }
 for(const [name,b]of old){
  const a=next.get(name),p=out.get(name),added=NEW_COLUMNS.filter(c=>c.relation===name);
  eq(a.relnatts,b.relnatts+added.length,'RELNATTS');
  eq(a.attributes.length,b.attributes.length+added.length,'ATTRIBUTE_COUNT');
  if(added.length){
   p.attributes=p.attributes.filter(x=>!added.some(c=>c.name===x.attname));p.relnatts=b.relnatts;
  }
  if(NULLABLE.includes(name)){
   const oldPrice=b.attributes.filter(x=>x.attname==='price_rsd'),newPrice=p.attributes.filter(x=>x.attname==='price_rsd');
   eq(oldPrice.length,1,'OLD_PRICE_COLUMN');eq(newPrice.length,1,'NEW_PRICE_COLUMN');
   eq(oldPrice[0].attnotnull,true,'OLD_PRICE_NOT_NULL');eq(newPrice[0].attnotnull,false,'REVIEWED_PRICE_NULLABILITY');
   newPrice[0].attnotnull=true;
  }
 }
 eq(pruned,before,'ALL_ORIGINAL_ATTRIBUTES_EXCEPT_REVIEWED_PRICE_NULLABILITY');
 return versions;
}
function replayImage(image){
 const out=clone(image);
 for(const column of NEW_COLUMNS){
  const row=out.find(r=>r.relation===column.relation),a=row.attributes.find(x=>x.attname===column.name);
  version(a.attoptions);a.attoptions=['pg_attver=DECLARED_NEW_COLUMN_VERSION'];
 }
 return out;
}

function comparePhysicalReplay(before,forward,restored,replayed){
 eq(restored,before,'SAVEPOINT_ALL_PHYSICAL_ATTRIBUTES_EXACT');
 const first=inspectForward(before,forward),second=inspectForward(before,replayed);
 const versions=NEW_COLUMNS.map(column=>{
  const key=column.relation+'.'+column.name;
  need(BigInt(second[key])>BigInt(first[key]),'REPLAY_VERSION_STRICTLY_ADVANCES');
  return {relation:column.relation,column:column.name,
   attnum:mapPhysical(before).get(column.relation).relnatts+column.offset,
   typeOid:column.typeOid,firstVersion:first[key],replayVersion:second[key],
   firstWalLsn:lsn(first[key]),replayWalLsn:lsn(second[key])};
 });
 const left=replayImage(forward),right=replayImage(replayed);
 eq(left,right,'ALL_OTHER850_ATTRIBUTES_EXACT');
 return {
  status:'PASS',scope:'TWO_REVIEWED_NEW_COLUMNS_RESERVED_PG_ATTVER_ONLY',
  rawHashes:{baseline812:digest(before),forward850:digest(forward),restored812:digest(restored),replay850:digest(replayed)},
  rawSavepointExact:true,rawForwardReplayExact:false,
  normalizedHashes:{forward850:digest(left),replay850:digest(right)},
  normalizedFields:NEW_COLUMNS.map(x=>({relation:x.relation,column:x.name,field:'attoptions.pg_attver'})),
  versions,reviewedNullableChanges:NULLABLE.map(relation=>({relation,column:'price_rsd',field:'attnotnull',before:true,after:false})),
  original812AttributesOtherwiseExact:true,allOther850AttributesExact:true,
  upstream:{repository:'postgres/postgres',commit:'bcbcbd5a23c6740a55d024a5e24c003fc1f2891a',
   path:'src/backend/catalog/README.attver.md',gitBlob:'fca1ab950aff1f65d841fee9b073a1843aee72c6',
   reason:'Reserved ADD COLUMN attribute versions use advancing WAL positions; only reviewed new columns are normalized.'}
 };
}
function safeField(field,value){
 if(value===null||typeof value==='boolean'||typeof value==='number')return value;
 if(['attname','attrelid','atttypid','attnum'].includes(field)&&typeof value==='string'&&/^[a-zA-Z_0-9.]{1,128}$/.test(value))return value;
 if(field==='attoptions'){
  let pgAttver=null,walLsn=null;
  if(Array.isArray(value)&&value.length===1&&/^pg_attver=[1-9][0-9]{0,19}$/.test(value[0])){
   const candidate=value[0].slice(10),n=BigInt(candidate);
   if(n<=18446744073709551615n){pgAttver=candidate;walLsn=lsn(candidate);}
  }
  return {sha256:digest(value),optionCount:Array.isArray(value)?value.length:null,pgAttver,walLsn};
 }
 return {sha256:digest(value===undefined?{absent:true}:value)};
}
function physicalDifference(left,right){
 const a=mapPhysical(left),b=mapPhysical(right),differences=[];let total=0;
 function record(relation,attnum,field,before,after){
  total++;
  if(differences.length<20)differences.push({relation,attnum,field,before:safeField(field,before),after:safeField(field,after)});
 }
 for(const relation of [...new Set([...a.keys(),...b.keys()])].sort()){
  const x=a.get(relation),y=b.get(relation);
  if(!x||!y){record(relation,null,'relationPresence',Boolean(x),Boolean(y));continue;}
  if(x.relnatts!==y.relnatts)record(relation,null,'relnatts',x.relnatts,y.relnatts);
  const ax=new Map(x.attributes.map(v=>[v.attnum,v])),by=new Map(y.attributes.map(v=>[v.attnum,v]));
  for(const attnum of [...new Set([...ax.keys(),...by.keys()])].sort((m,n)=>m-n)){
   const p=ax.get(attnum),q=by.get(attnum);
   if(!p||!q){record(relation,attnum,'attributePresence',Boolean(p),Boolean(q));continue;}
   for(const field of [...new Set([...Object.keys(p),...Object.keys(q)])].sort())
    if(canonical(p[field]===undefined?{absent:true}:p[field])!==canonical(q[field]===undefined?{absent:true}:q[field]))
     record(relation,attnum,field,p[field],q[field]);
  }
 }
 return {leftRawSha256:digest(left),rightRawSha256:digest(right),totalDifferences:total,shownDifferences:differences.length,differences};
}
module.exports={PHASES,NORMALIZE_FIELDS,NEW_COLUMNS,NULLABLE,normalizeCapture,inspectForward,comparePhysicalReplay,physicalDifference};
