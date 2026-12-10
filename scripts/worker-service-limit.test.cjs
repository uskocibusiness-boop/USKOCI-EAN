'use strict';
// ROOT MASTER 09.12.2026 (Dopune 1–3): one technical worker-profile bound, the same in Edge, app and SQL.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),ts=require('typescript');
const read=rel=>fs.readFileSync(path.join(__dirname,rel),'utf8');
const forward=read('sql/worker_service_limit_20261209.sql'),rollback=read('sql/rollback_worker_service_limit_20261209.sql');
const app=(()=>{const m={exports:{}};new Function('module','exports',ts.transpileModule(read('../src/contracts/workerRegions.ts'),
 {compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText)(m,m.exports);return m.exports;})();
const bodies=sql=>sql.split(/(?=CREATE OR REPLACE FUNCTION )/).slice(1).map(b=>b.slice(0,b.indexOf('$function$;')+11));
const md5s=(sql,tag)=>[...sql.slice(sql.indexOf(`DO $${tag}$`)).split(`END $${tag}$`)[0].matchAll(/IS DISTINCT FROM '([0-9a-f]{32})'/g)].map(m=>m[1]);
test('Edge and app use the same profile bounds',async()=>{
 const edge=await import('../supabase/functions/_shared/workerRegions.mjs');
 assert.equal(edge.WORKER_SERVICE_LIMIT,100);assert.equal(edge.WORKER_SERVICE_MODE_LIMIT,200);
 assert.equal(app.WORKER_SERVICE_LIMIT,edge.WORKER_SERVICE_LIMIT);assert.equal(app.WORKER_SERVICE_MODE_LIMIT,edge.WORKER_SERVICE_MODE_LIMIT);
 assert.equal(edge.WORKER_CAPTURE_BYTES,262144);
});
test('SQL package raises every service/slot/byte bound to the same values and leaves no 12/24 bound',async()=>{
 const edge=await import('../supabase/functions/_shared/workerRegions.mjs');
 const fwd=bodies(forward),old=bodies(rollback);
 assert.equal(fwd.length,24);assert.equal(old.length,24);
 for(const b of fwd){
  assert.doesNotMatch(b,/BETWEEN 1 AND (12|24)\b|array_length\([^;]*?\)\s*>\s*(12|24|50)\b|(column_size|octet_length)\([^)]*\)(::text)?\)?\s*[<>]=?\s*(4000|8000|16000|18000|24576)\b/,b.slice(0,120));
  assert.match(b,new RegExp(`\\b(${edge.WORKER_SERVICE_LIMIT}|${edge.WORKER_SERVICE_MODE_LIMIT}|${edge.WORKER_CAPTURE_BYTES}|32768|65536)\\b`));
 }
 assert.match(forward,/jsonb_array_length\(proposals\) <= 200/);assert.match(forward,/jsonb_array_length\(provider_capacity_draft\) <= 100/);
 assert.match(forward,/skills'\) NOT BETWEEN 1 AND 100/);
});
test('forward and rollback guard each other (preimage ↔ postimage) and both run in one transaction',()=>{
 for(const sql of [forward,rollback]){assert.match(sql,/^BEGIN;$/m);assert.match(sql,/^COMMIT;$/m);}
 assert.deepEqual(md5s(forward,'post'),md5s(rollback,'pre'));
 assert.deepEqual(md5s(rollback,'post'),md5s(forward,'pre'));
 assert.equal(md5s(forward,'pre').length,24);
});
