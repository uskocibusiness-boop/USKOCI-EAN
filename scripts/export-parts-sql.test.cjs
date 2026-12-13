'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { fixture, crossing, checkPart, before, definitions, read, directory, PART, A, B, sha, md5 } = require('./export-parts-fixture.cjs');

test('captured live claim rejects the >8 MiB fixture; candidate admits boundary-1, boundary, boundary+1 without changing its bytes', async t => {
  const old=await fixture(t,false);await old.source(crossing());const rejected=await old.request();
  assert.equal((await old.claim(rejected.receiptId)).code,'EXPORT_SNAPSHOT_TOO_LARGE');
  assert.equal((await old.receipt(rejected.receiptId)).status,'FAILED');
  await old.applyCandidate();
  for (const size of [PART-1,PART,PART+1]) {
    const text='{"value":"'+'x'.repeat(size-12)+'"}', original=Buffer.from(text);
    assert.equal(original.length,size);await old.source(text);
    const req=await old.request('export_parts_boundary_'+size), first=await old.claim(req.receiptId);
    let part=first; const delivered=[];
    while(part.kind==='CLAIMED'){delivered.push(checkPart(part,original));part=await old.ack(part);}
    assert.equal(part.kind,'UPLOADED');assert.equal(sha(Buffer.concat(delivered)),sha(original));
    assert.equal((await old.complete(part)).status,'READY');
    assert.equal((await old.artifact()).snapshot_text,null);
  }
});

test('one immutable generation survives live-row changes, unknown lease and same-part ACK replay; UTF8 parts join byte-for-byte', async t => {
  const f=await fixture(t), text=crossing(), original=Buffer.from(text); await f.source(text);
  const req=await f.request(), first=await f.claim(req.receiptId);const bytes0=checkPart(first,original);
  assert.throws(()=>new TextDecoder('utf-8',{fatal:true}).decode(bytes0));
  await f.source('{"fixture":"changed after generation"}');
  await f.db.query("update private.data_export_artifacts set lease_until=clock_timestamp()-interval '1 second' where id=$1",[first.artifactGeneration]);
  const resumed=await f.claim(req.receiptId);assert.equal(resumed.artifactGeneration,first.artifactGeneration);assert.notEqual(resumed.attemptId,first.attemptId);
  assert.equal(resumed.sha256,first.sha256);checkPart(resumed,original);
  await assert.rejects(f.ack(first),/EXPORT_ATTEMPT_STALE/);
  await assert.rejects(f.call('public.rpc_fail_data_export',[req.receiptId,first.attemptId,'EXPORT_WORKER_FAILED',true]),/EXPORT_ATTEMPT_STALE/);
  await assert.rejects(f.complete(resumed),/EXPORT_ARTIFACT_MISMATCH/);
  await assert.rejects(f.ack(resumed,true,{index:1}),/EXPORT_ARTIFACT_MISMATCH/);
  const next=await f.ack(resumed), replay=await f.ack(resumed);
  assert.equal(next.partIndex,1);assert.equal(replay.partIndex,1);assert.equal((await f.artifact()).uploaded_part_count,1);
  const bytes1=checkPart(next,original);assert.throws(()=>new TextDecoder('utf-8',{fatal:true}).decode(bytes1));
  const joined=Buffer.concat([bytes0,bytes1]);assert.equal(sha(joined),sha(original));assert.equal(JSON.parse(joined.toString('utf8')).value,JSON.parse(text).value);
  const uploaded=await f.ack(next);assert.equal((await f.complete(uploaded)).status,'READY');
  assert.equal((await f.complete(uploaded)).idempotentReplay,true);
  const a=await f.artifact();assert.equal(a.snapshot_text,null);assert.deepEqual(a.part_sha256,[sha(bytes0),sha(bytes1)]);
});

test('ordinary progress can finish on the fifth allowed retry; it never spends an attempt per part', async t => {
  const f=await fixture(t);await f.source(crossing());const req=await f.request();let part=await f.claim(req.receiptId);
  for(let i=1;i<5;i++){
    await f.call('public.rpc_fail_data_export',[req.receiptId,part.attemptId,'EXPORT_UPLOAD_FAILED',true]);
    await f.db.query('update public.data_export_requests set export_next_attempt_at=null where id=$1',[req.receiptId]);
    const previous=part;part=await f.claim(req.receiptId);assert.equal(part.artifactGeneration,previous.artifactGeneration);assert.notEqual(part.attemptId,previous.attemptId);
    assert.equal((await f.receipt(req.receiptId)).export_attempt_count,i+1);
  }
  assert.equal((await f.ack(part,false)).kind,'YIELDED');
  const last=await f.claim(req.receiptId);assert.equal(last.partIndex,1);assert.equal((await f.receipt(req.receiptId)).export_attempt_count,5);
  assert.equal((await f.artifact()).attempt_number,5);
  assert.equal((await f.complete(await f.ack(last))).status,'READY');
});

test('download ownership/grants use the frozen complete manifest after temporary PII is purged; revoke clears access', async t => {
  const f=await fixture(t);await f.source(crossing());const req=await f.request();let part=await f.claim(req.receiptId);
  while(part.kind==='CLAIMED')part=await f.ack(part);await f.complete(part);
  const grant=await f.call('public.rpc_authorize_data_export_download',[req.receiptId,part.artifactGeneration]);
  const target=await f.call('public.rpc_resolve_data_export_download',[req.receiptId,grant.downloadGrantId,A]);
  assert.equal(target.byteLength,part.byteLength);assert.equal(target.partSha256.length,2);assert.equal((await f.artifact()).snapshot_text,null);
  await assert.rejects(f.call('public.rpc_resolve_data_export_download',[req.receiptId,grant.downloadGrantId,B]),/DATA_EXPORT_REQUEST_NOT_FOUND/);
  await f.db.query("select set_config('test.uid',$1,false)",[B]);
  assert.equal(await f.call('public.rpc_confirm_data_export_download',[req.receiptId,grant.downloadGrantId]),false);
  await assert.rejects(f.call('public.rpc_authorize_data_export_download',[req.receiptId,part.artifactGeneration]),/DATA_EXPORT_REQUEST_NOT_FOUND/);
  await f.db.query("select set_config('test.uid',$1,false)",[A]);
  assert.equal(await f.call('public.rpc_confirm_data_export_download',[req.receiptId,grant.downloadGrantId]),true);
  await f.call('private.revoke_data_export_receipt',[req.receiptId,A]);
  assert.equal(await f.call('public.rpc_confirm_data_export_download',[req.receiptId,grant.downloadGrantId]),false);
  await assert.rejects(f.call('public.rpc_resolve_data_export_download',[req.receiptId,grant.downloadGrantId,A]),/EXPORT_NOT_READY/);
});

test('partial expiry purges the one frozen source; cleanup owns every known path and closure rejects a remaining later part', async t => {
  const f=await fixture(t);await f.source(crossing());const req=await f.request(),first=await f.claim(req.receiptId);
  await f.ack(first,false);
  await f.db.query("update private.data_export_artifacts set snapshot_expires_at=clock_timestamp()-interval '1 second' where id=$1",[first.artifactGeneration]);
  await f.call('private.data_export_maintenance',[25]);
  assert.equal((await f.receipt(req.receiptId)).status,'EXPIRED');assert.equal((await f.artifact()).snapshot_text,null);
  assert.equal((await f.claim(req.receiptId)).kind,'NONE');
  const cleanup=await f.call('public.rpc_claim_data_export_cleanup',[req.receiptId,A]);assert.equal(cleanup.partCount,2);assert.equal(cleanup.objectPath,first.objectPath);
  const block=definitions.find(([,name])=>name==='private.closure_redaction_patch_v5')[0];
  const condition=block.match(/if r='private\.data_export_artifacts' and (exists\([\s\S]*?)\n  then raise exception 'ERASURE_STORAGE_NOT_CLEAN'/)[1];
  await f.db.query('insert into storage.objects values($1,$2)',['data-export-artifacts',first.objectPath+'.1.part']);
  const sql=condition.replace(/t->>'object_path'/g,"$1::text");
  assert.equal((await f.db.query('select '+sql+' blocked',[first.objectPath])).rows[0].blocked,true);
  await f.db.exec('delete from storage.objects');
  assert.equal((await f.db.query('select '+sql+' blocked',[first.objectPath])).rows[0].blocked,false);
  await f.call('public.rpc_complete_data_export_cleanup',[req.receiptId,first.artifactGeneration,cleanup.cleanupAttemptId,true]);
  const settled=await f.artifact();assert.equal(settled.cleanup_deleted,true);assert.ok(settled.deleted_at);assert.ok(settled.cleanup_next_at);
});

test('an uploaded prefix can finish after temporary snapshot expiry without recomputation; incomplete data and non-service ACK stay closed', async t => {
  const f=await fixture(t);const req=await f.request(),first=await f.claim(req.receiptId),uploaded=await f.ack(first);
  await f.db.query("update private.data_export_artifacts set snapshot_expires_at=clock_timestamp()-interval '1 second',lease_until=clock_timestamp()-interval '1 second' where id=$1",[first.artifactGeneration]);
  await f.call('private.data_export_maintenance',[25]);assert.equal((await f.artifact()).snapshot_text,null);
  const resume=await f.claim(req.receiptId);assert.equal(resume.kind,'UPLOADED');assert.equal(resume.artifactGeneration,uploaded.artifactGeneration);
  assert.equal((await f.complete(resume)).status,'READY');
  await f.db.exec("select set_config('test.role','authenticated',false)");
  await assert.rejects(f.ack(first),/SERVICE_ROLE_REQUIRED/);
  assert.equal((await f.db.query("select has_function_privilege('authenticated','public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)','EXECUTE') allowed")).rows[0].allowed,false);
  assert.equal((await f.db.query("select has_function_privilege('service_role','public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)','EXECUTE') allowed")).rows[0].allowed,true);
});

test('candidate keeps full projection/policy/hold source, pins new R10 owners and blocks destructive rollback after multipart data', () => {
  const manifest=JSON.parse(read(directory+'manifest.json'));
  for(const name of ['data_export_snapshot','data_export_policy_binding','data_export_dataset_catalog','data_export_projection_sha_v5']){
    const f=before[name];assert.equal(md5(f.definition.match(/AS \$function\$([\s\S]*?)\$function\$/)[1]),f.body_md5);
    assert.equal(manifest.preservedProjection[name],f.body_md5);
    assert.ok(!definitions.some(([,full])=>full===f.schema+'.'+name));
  }
  assert.ok(!definitions.some(([,name])=>name==='private.closure_blockers_v5'));
  assert.match(before.closure_blockers_v5.definition,/retention_holds where account_id=a and active/);
  assert.ok(manifest.r10SourceInventoryAdded.includes('public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)'));
  assert.match(read(directory+'rollback.sql'),/LAB_EXPORT_PARTS_ROLLBACK_HAS_NEW_LIFECYCLE_DATA/);
  assert.doesNotMatch(read(directory+'forward.sql'),/update private\.retention_policy|set .*active.*true|delete from private\.data_export_artifacts/i);
  assert.equal(manifest.readinessAdvanced,false);assert.equal(manifest.projectionChanged,false);
});

test('actual export DDL rollback/replay restores old definitions and preserves a completed compatible copy; multipart rollback is refused',async t=>{
 const f=await fixture(t), req=await f.request(),first=await f.claim(req.receiptId);await f.complete(await f.ack(first));
 const saved=await f.artifact(),oldRow={...saved};delete oldRow.part_sha256;delete oldRow.uploaded_part_count;delete oldRow.worker_claim_id;
 const rollback=read(directory+'rollback.sql'),guard=rollback.match(/ IF EXISTS\(SELECT 1 FROM private\.data_export_artifacts WHERE byte_length>8388608[\s\S]*? END IF;/)[0];
 await f.db.exec('DO $probe$ BEGIN\n'+guard+'\nEND $probe$;');
 const restore=read(directory+'rollback-definitions.sql');
 for(const match of restore.matchAll(/CREATE OR REPLACE FUNCTION ([\w.]+)\([\s\S]*?AS \$function\$[\s\S]*?\$function\$;/g)){
  if(match[1].includes('data_export'))await f.db.exec(match[0]);
 }
 await f.db.exec(restore.slice(restore.indexOf('DROP FUNCTION public.rpc_record_data_export_part')));
 assert.deepEqual(await f.artifact(),oldRow);
 for(const [name,expected] of Object.entries(before).filter(([name])=>['rpc_claim_data_export','rpc_complete_data_export','rpc_fail_data_export','rpc_renew_data_export_lease','rpc_resolve_data_export_download','data_export_maintenance','revoke_data_export_receipt'].includes(name))){
  const actual=(await f.db.query('select md5(prosrc) hash,proacl::text acl from pg_proc where proname=$1',[name])).rows[0];
  assert.equal(actual.hash,expected.body_md5);assert.equal(actual.acl,expected.acl);
 }
 assert.equal((await f.db.query("select to_regproc('public.rpc_record_data_export_part') f")).rows[0].f,null);
 assert.deepEqual((await f.db.query('select allowed_mime_types mime from storage.buckets')).rows[0].mime,['application/json']);
 await f.applyCandidate();const restored=await f.artifact();assert.equal(restored.id,saved.id);assert.equal(restored.sha256,saved.sha256);assert.equal(restored.snapshot_text,null);
 assert.equal(restored.uploaded_part_count,1);assert.deepEqual(restored.part_sha256,[restored.sha256]);
 await f.source(crossing());const large=await f.request('export_parts_new_large_02');await f.claim(large.receiptId);
 const count=(await f.db.query('select count(*)::int n from private.data_export_artifacts')).rows[0].n;
 await assert.rejects(f.db.exec('DO $probe$ BEGIN\n'+guard+'\nEND $probe$;'),/LAB_EXPORT_PARTS_ROLLBACK_HAS_NEW_LIFECYCLE_DATA/);
 assert.equal((await f.db.query('select count(*)::int n from private.data_export_artifacts')).rows[0].n,count);
});
