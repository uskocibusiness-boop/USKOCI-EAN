'use strict';
// ROOT MASTER 09.12.2026: V2 Save freezes only the SERVICE's own path fingerprint; readers accept both shapes.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const read=rel=>fs.readFileSync(path.join(__dirname,rel),'utf8');
const forward=read('sql/scope_witness_rationalization_20261209.sql'),rollback=read('sql/rollback_scope_witness_rationalization_20261209.sql');
const bodies=sql=>Object.fromEntries(sql.split(/(?=CREATE OR REPLACE FUNCTION )/).slice(1)
 .map(b=>[/FUNCTION ([\w.]+)\(/.exec(b)[1],b.slice(0,b.indexOf('$function$;')+11)]));
const md5s=(sql,tag)=>[...sql.slice(sql.indexOf(`DO $${tag}$`)).split(`END $${tag}$`)[0].matchAll(/IS DISTINCT FROM '([0-9a-f]{32})'/g)].map(m=>m[1]);
test('Save stores one path fingerprint; no descendant enumeration or size failure remains',()=>{
 const commit=bodies(forward)['private.taxonomy_commit_signed_capture_v2'];
 assert.doesNotMatch(commit,/taxonomy_review_scope_witness_v2|'scopeWitness'|SCOPE_WITNESS_TOO_LARGE/);
 assert.match(commit,/taxonomy_service_path_witness_v2\(\(v_item->>'categoryId'\)::uuid,v_item->>'mode'\) w\s+WHERE w\.depth=0/);
 assert.match(commit,/jsonb_build_object\('pathFingerprint',v_coverage\)/);
 assert.match(forward,/DROP FUNCTION private\.taxonomy_review_scope_witness_v2\(uuid,text\);/);
});
test('every reader compares the own fingerprint and still accepts the immutable old witness',()=>{
 const b=bodies(forward);
 for(const name of ['private.worker_bind_confirmed_review_v1','private.worker_ai_service_mode_context_v1','private.worker_remote_only_activation_ready_v1','public.rpc_worker_service_from_application']){
  assert.match(b[name],/\((\w+)->>'pathFingerprint'=([\w.]+) OR \1->'scopeWitness' @> jsonb_build_array\(jsonb_build_object\('categoryId',[\w.]+,'pathFingerprint',\2\)\)\)/,name);
 }
});
test('forward and rollback guard each other and rollback restores the function with its private ACL',()=>{
 assert.deepEqual(md5s(forward,'post'),md5s(rollback,'pre'));
 assert.deepEqual(md5s(rollback,'post'),md5s(forward,'pre'));
 assert.equal(md5s(forward,'pre').length,6);
 assert.match(rollback,/REVOKE ALL ON FUNCTION private\.taxonomy_review_scope_witness_v2\(uuid,text\) FROM PUBLIC, anon, authenticated, service_role;/);
 assert.match(rollback,/\{postgres=X\/postgres\}/);
});
