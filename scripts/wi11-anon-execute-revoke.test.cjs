'use strict';
// WI-11 EXECUTE matrix: anon/PUBLIC lose EXECUTE on two functions that already require auth.uid(); authenticated keeps it.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const load=n=>fs.readFileSync(path.join(__dirname,'sql',n),'utf8');
const pkg=load('wi11_anon_execute_revoke_20261206.sql'),rollback=load('rollback_wi11_anon_execute_revoke_20261206.sql');
async function db(){
 const d=new PGlite();
 await d.exec(`create role anon; create role authenticated; create role service_role;
 create function public.rpc_delete_abandoned_intake_conversation(p uuid) returns boolean language sql as $$select true$$;
 create function public.my_cloud_profile_bundle() returns jsonb language sql as $$select '{}'::jsonb$$;
 grant execute on function public.rpc_delete_abandoned_intake_conversation(uuid) to anon,authenticated,service_role;
 grant execute on function public.my_cloud_profile_bundle() to anon,authenticated,service_role;`);
 return d;
}
const can=async(d,role,fn)=>(await d.query(`select has_function_privilege($1,$2,'execute') v`,[role,fn])).rows[0].v;
test('package: anon loses EXECUTE, authenticated and service_role keep it; rollback restores',async t=>{
 const d=await db();
 const owner=(await d.query('select current_user u')).rows[0].u;
 if(owner!=='postgres'){t.skip('PGlite owner is not postgres; ACL strings differ');await d.close();return;}
 assert.equal(await can(d,'anon','public.my_cloud_profile_bundle()'),true);
 await d.exec(pkg);
 for(const fn of ['public.my_cloud_profile_bundle()','public.rpc_delete_abandoned_intake_conversation(uuid)']){
  assert.equal(await can(d,'anon',fn),false,fn);assert.equal(await can(d,'authenticated',fn),true,fn);assert.equal(await can(d,'service_role',fn),true,fn);
 }
 await assert.rejects(d.exec(pkg),/WI11_PREFLIGHT_ACL_MISMATCH/,'a second run stops at the preflight');
 await d.exec(rollback);assert.equal(await can(d,'anon','public.my_cloud_profile_bundle()'),true);
 await d.close();
});
test('package text: only REVOKE of anon/PUBLIC, guarded by exact pre/post ACL',()=>{
 assert.doesNotMatch(pkg,/^\s*(create|alter|drop|grant)\b/im);
 assert.match(pkg,/WI11_PREFLIGHT_ACL_MISMATCH/);assert.match(pkg,/WI11_POSTFLIGHT_ACL_MISMATCH/);
 assert.equal((pkg.match(/revoke execute/gi)||[]).length,2);
});
