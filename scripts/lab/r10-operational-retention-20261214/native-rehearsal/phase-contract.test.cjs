'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {comparePhysicalReplay,physicalDifference}=require('./phase-contract.cjs');
const clone=v=>JSON.parse(JSON.stringify(v));
function column(parent,number,name,type,notNull=false,options=null){
 return {attrelid:parent,attnum:number,attname:name,atttypid:type,attnotnull:notNull,
  attisdropped:false,atthasdef:false,atthasmissing:false,attidentity:'',attgenerated:'',
  attoptions:options,attacl:null,attmissingval:null,attstorage:'x',attcompression:'',
  attcollation:'0',attstattarget:null,attlen:-1,attbyval:false,attalign:'i',attndims:0,
  attcacheoff:-1,atttypmod:-1,attislocal:true,attinhcount:0};
}
function images(){
 const before=[
  {relation:'private.retention_jobs',relnatts:4,attributes:[
   column('60001',1,'id','2950',true),column('60001',2,'agreement_id','2950',false,['pg_attver=41']),
   column('60001',3,'group_id','2950',false,['pg_attver=42']),
   {...column('60001',4,'........pg.dropped.4........','0'),attisdropped:true}
  ]},
  {relation:'public.marketplace_response_versions',relnatts:2,attributes:[column('60002',1,'id','2950',true),column('60002',2,'price_rsd','23',true)]},
  {relation:'public.marketplace_responses',relnatts:2,attributes:[column('60003',1,'id','2950',true),column('60003',2,'price_rsd','23',true)]}
 ];
 const first=clone(before);
 first[0].relnatts=6;first[0].attributes.push(
  column('60001',5,'media_relation','25',false,['pg_attver=9007199254740993']),
  column('60001',6,'media_asset_id','2950',false,['pg_attver=9007199254740995']));
 first[1].attributes[1].attnotnull=false;first[2].attributes[1].attnotnull=false;
 const replay=clone(first);
 replay[0].attributes[4].attoptions=['pg_attver=9007199254740997'];
 replay[0].attributes[5].attoptions=['pg_attver=9007199254740999'];
 return {before,first,restored:clone(before),replay};
}
const compare=v=>comparePhysicalReplay(v.before,v.first,v.restored,v.replay);
test('only two reviewed new versions normalize while both price nullability changes and raw SAVEPOINT remain exact',()=>{
 const v=images(),result=compare(v);
 assert.equal(result.status,'PASS');assert.equal(result.rawSavepointExact,true);
 assert.equal(result.rawForwardReplayExact,false);
 assert.equal(result.rawHashes.baseline812,result.rawHashes.restored812);
 assert.notEqual(result.rawHashes.forward850,result.rawHashes.replay850);
 assert.equal(result.normalizedHashes.forward850,result.normalizedHashes.replay850);
 assert.deepEqual(result.versions.map(x=>[x.firstVersion,x.replayVersion]),[
  ['9007199254740993','9007199254740997'],['9007199254740995','9007199254740999']]);
 assert.equal(result.reviewedNullableChanges.length,2);
 const difference=physicalDifference(v.first,v.replay);
 assert.equal(difference.totalDifferences,2);
 assert.ok(difference.differences.every(x=>x.field==='attoptions'&&x.before.pgAttver&&x.after.pgAttver));
});
test('SAVEPOINT rejects raw changes even to reserved versions and dropped positions',()=>{
 for(const mutate of [
  v=>v.restored[0].attributes[1].attoptions=['pg_attver=43'],
  v=>v.restored[0].attributes[3].attnum=5,
  v=>v.restored[1].attributes[1].attnotnull=false
 ]){const v=images();mutate(v);assert.throws(()=>compare(v),/SAVEPOINT_ALL_PHYSICAL_ATTRIBUTES_EXACT/);}
});
test('old-column options, extra new options, type/parent/position drift and unreviewed nullability never pass',()=>{
 for(const mutate of [
  v=>v.first[0].attributes[1].attoptions=['pg_attver=43'],
  v=>v.replay[0].attributes[4].attoptions.push('n_distinct=1'),
  v=>v.replay[0].attributes[5].atttypid=2950,
  v=>v.replay[0].attributes[5].attrelid='99999',
  v=>v.replay[0].attributes[5].attnum=7,
  v=>v.replay[0].attributes[0].attnotnull=false,
  v=>v.replay[1].attributes[1].attnotnull=true,
  v=>v.replay[0].attributes[4].attstorage='p'
 ]){const v=images();mutate(v);assert.throws(()=>compare(v),/R10_OPERATIONAL_NATIVE_/);}
});
test('new-column versions must be canonical nonzero uint64 values and strictly advance',()=>{
 for(const value of ['9007199254740993','9007199254740992','0','09007199254740997','18446744073709551616','1/00000002']){
  const v=images();v.replay[0].attributes[4].attoptions=['pg_attver='+value];
  assert.throws(()=>compare(v),/R10_OPERATIONAL_NATIVE_(REPLAY_VERSION_STRICTLY_ADVANCES|NEW_COLUMN_VERSION_FORMAT|NEW_COLUMN_VERSION_RANGE)/);
 }
 const v=images();v.first[0].attributes[4].attoptions=['pg_attver=18446744073709551614'];v.replay[0].attributes[4].attoptions=['pg_attver=18446744073709551615'];
 assert.equal(compare(v).versions[0].replayVersion,'18446744073709551615');
});
