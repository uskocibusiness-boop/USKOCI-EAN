'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {comparePhysicalReplay,physicalHash}=require('./phase-run.cjs');
const copy=value=>JSON.parse(JSON.stringify(value));
// Independent expected columns and original version pairs observed in native
// run49229145262. This unit fixture contains catalog metadata, not a DB claim.
const added=[
 ['private.retention_jobs','agreement_id',22,2950,'76832888','77066288'],
 ['private.retention_jobs','group_id',23,2950,'76834104','77067496'],
 ['public.agreement_execution','cancelled_at',12,1184,'76870320','77102912'],
 ['public.agreement_execution','cancelled_at_source',13,25,'76871072','77103688'],
];
function input(){
 // pg_attribute's oid fields are JSON strings in native PostgreSQL17.12.
 // jsonfuncs.c/jsonb.c at702b3dc8 classify oid as JSONTYPE_OTHER, not NUMERIC.
 const relation=(name,oid,count)=>({relation:name,oid:String(oid),relnatts:count,
  attributes:Array.from({length:count},(_,i)=>({attrelid:String(oid),attname:i===7?'........pg.dropped.8........':'old_'+(i+1),
   attnum:i+1,atttypid:i===7?'0':'23',attlen:4,attcacheoff:-1,attnotnull:false,attisdropped:i===7,
   attoptions:['pg_attver='+String(1000+i)],attacl:null,attfdwoptions:null,attmissingval:null}))});
 const baseline=[relation('private.retention_jobs',41001,21),relation('public.agreement_execution',41002,11),
  relation('public.untouched',41003,2)];
 const forward=copy(baseline),replay=copy(baseline);
 for(const [name,column,attnum,typeOid,fv,rv]of added){
  for(const [rows,version]of [[forward,fv],[replay,rv]]){
   const parent=rows.find(r=>r.relation===name);
   parent.attributes.push({attrelid:parent.oid,attname:column,attnum,atttypid:String(typeOid),attlen:typeOid===25?-1:typeOid===1184?8:16,
    attcacheoff:-1,attnotnull:false,attisdropped:false,attoptions:['pg_attver='+version],
    attacl:null,attfdwoptions:null,attmissingval:null});
   parent.relnatts++;
  }
 }
 return {baseline,forward,replay};
}
const run=v=>comparePhysicalReplay(v.baseline,v.forward,v.replay);
const first=v=>v.replay[0].attributes.find(a=>a.attnum===22);
test('admits only the four observed monotonic attribute versions without modifying raw images',()=>{
 const v=input(),before=copy(v),result=run(v);
 assert.deepEqual(v,before);
 assert.equal(result.rawPhysicalExact,false);assert.equal(result.allowedDifferenceCount,4);
 assert.equal(result.baselineColumnsAbsent,true);assert.equal(result.originalPhysicalAttributesExact,true);
 assert.equal(result.allOtherPhysicalFieldsExact,true);
 assert.equal(result.normalizedForwardPhysicalSha256,result.normalizedReplayPhysicalSha256);
 assert.notEqual(physicalHash(v.forward),physicalHash(v.replay));
 assert.deepEqual(result.columns.map(c=>[c.relation,c.column,c.attnum,c.typeOid,c.forwardVersionDecimal,c.replayVersionDecimal]),added);
 // The guard must compare uint64 exactly, beyond JavaScript Number precision.
 const large=input(),max=0xffffffffffffffffn;
 for(const [index,[name,,attnum]]of added.entries()){
  large.forward.find(r=>r.relation===name).attributes.find(a=>a.attnum===attnum).attoptions=['pg_attver='+String(max-8n+BigInt(index))];
  large.replay.find(r=>r.relation===name).attributes.find(a=>a.attnum===attnum).attoptions=['pg_attver='+String(max-3n+BigInt(index))];
 }
 assert.equal(run(large).columns[3].replayVersionDecimal,'18446744073709551615');
});
test('never normalizes an original column or reuses a baseline physical position',()=>{
 const changes=[
  ['old column version',v=>{v.replay[0].attributes[0].attoptions=['pg_attver=999999'];}],
  ['old column changed in both new images',v=>{for(const r of [v.forward,v.replay])r[0].attributes[0].attoptions=['pg_attver=999999'];}],
  ['baseline already has the column name',v=>{v.baseline[0].attributes[0].attname='agreement_id';}],
  ['baseline already has the physical slot',v=>{v.baseline[0].attributes[0].attnum=22;}],
 ];
 for(const [name,change]of changes){const v=input();change(v);assert.throws(()=>run(v),assert.AssertionError,name);}
});
test('rejects every other option, type, position, relation OID and dropped-column change',()=>{
 const changes=[
  ['another attribute option',v=>{first(v).attoptions.push('n_distinct=2');}],
  ['attribute type',v=>{first(v).atttypid='25';}],
  ['incorrect numeric oid wire type',v=>{first(v).atttypid=2950;}],
  ['attribute position',v=>{first(v).attnum=24;}],
  ['relation OID',v=>{v.replay[0].oid=String(BigInt(v.replay[0].oid)+1n);}],
  ['dropped column position',v=>{v.replay[0].attributes[7].attnum=99;}],
  ['unrelated old attribute',v=>{v.replay[2].attributes[0].attnotnull=true;}],
 ];
 for(const [name,change]of changes){const v=input();change(v);assert.throws(()=>run(v),assert.AssertionError,name);}
});
test('requires one canonical nonzero uint64 version that strictly advances',()=>{
 for(const value of ['76832888','76832887','0','-1','077066288','18446744073709551616','77066288x']){
  const v=input();first(v).attoptions=['pg_attver='+value];
  assert.throws(()=>run(v),assert.AssertionError,value);
 }
 const duplicate=input();first(duplicate).attoptions.push('pg_attver=77066289');
 assert.throws(()=>run(duplicate),assert.AssertionError,'duplicate reserved version');
});
