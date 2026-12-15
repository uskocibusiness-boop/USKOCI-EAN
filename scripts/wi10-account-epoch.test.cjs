'use strict';
// WI-10: one account epoch in the existing session store. Readers stop in the same tick an account changes (no 100 ms
// polling), and a restore that answers after the 8 s splash bound is not lost as a sign-out (F-314).
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHarness,ROOT}=require('./ux-component-harness.cjs');

function store({restore,restricted=false}){
 const auth={listener:null};
 const timers=[];
 const h=createHarness({
  'src/data/supabaseClient.ts':{supabaseKlijent:()=>({auth:{onAuthStateChange:fn=>{auth.listener=fn;},getSession:()=>restore.promise}})},
  'src/data/authFailureClasses.ts':{isRestrictedAccountSignal:()=>restricted,restrictedRefreshRefusal:()=>null},
  'src/store/povratniCilj.ts':{povratniCilj:{captureSessionCleanup:()=>null,snapshot:async()=>null}},
  react:{useSyncExternalStore:()=>null},
 },{'src/store/sesija.ts':{setTimeout:(fn,ms)=>{timers.push({fn,ms});return timers.length;},clearTimeout:id=>{if(timers[id-1])timers[id-1].fn=null;}}});
 return {s:h.load('src/store/sesija.ts'),auth,timers};
}
const deferred=()=>{let resolve;const promise=new Promise(r=>{resolve=r;});return{promise,resolve};};
const session=id=>({user:{id},access_token:'t'});
const flush=()=>new Promise(r=>setImmediate(r));

test('account change is announced synchronously: A -> B -> A and sign-out each fire once; token refresh does not',async()=>{
 const restore=deferred();const {s,auth}=store({restore});s.inicijalizujSesiju();
 const seen=[];const off=s.onAccountChange(()=>seen.push(s.sesijaSada().user?.id??null));
 auth.listener('SIGNED_IN',session('A'));
 auth.listener('TOKEN_REFRESHED',session('A'));
 auth.listener('SIGNED_IN',session('B'));
 auth.listener('SIGNED_IN',session('A'));
 auth.listener('SIGNED_OUT',null);
 assert.deepEqual(seen,['A','B','A',null]);
 off();auth.listener('SIGNED_IN',session('C'));assert.equal(seen.length,4,'unsubscribe stops delivery');
});
test('duplicate startup and foreground Auth snapshots do not restart session-owned readers',async()=>{
 const restore=deferred();const {s,auth}=store({restore});s.inicijalizujSesiju();
 const stored=session('A');
 restore.resolve({data:{session:stored},error:null});await flush();
 const epoch=s.sesijaSada().sessionEpoch;
 auth.listener('INITIAL_SESSION',{...stored,user:{...stored.user}});
 auth.listener('SIGNED_IN',{...stored,user:{...stored.user}});
 assert.equal(s.sesijaSada().sessionEpoch,epoch);
 auth.listener('TOKEN_REFRESHED',{...stored,access_token:'rotated'});
 assert.equal(s.sesijaSada().sessionEpoch,epoch+1,'new credentials are a new session incarnation');
 auth.listener('USER_UPDATED',{...stored,access_token:'rotated'});
 assert.equal(s.sesijaSada().sessionEpoch,epoch+2,'profile changes still publish');
});
test('a duplicate empty initial event after splash timeout does not discard a late stored session',async()=>{
 const restore=deferred();const {s,auth,timers}=store({restore});s.inicijalizujSesiju();
 timers.find(t=>t.ms===8000).fn();
 auth.listener('INITIAL_SESSION',null);
 assert.equal(s.sesijaSada().restoreUnknown,true);
 assert.equal(s.sesijaSada().isLoaded,false);
 restore.resolve({data:{session:session('A')},error:null});await flush();
 assert.equal(s.sesijaSada().user?.id,'A');
});
test('F-314: a stored session that answers after the 8 s bound is accepted, not lost',async()=>{
 const restore=deferred();const {s,timers}=store({restore});s.inicijalizujSesiju();
 const bound=timers.find(t=>t.ms===8000);assert.ok(bound);bound.fn();
 assert.equal(s.sesijaSada().isLoaded,false);assert.equal(s.sesijaSada().restoreUnknown,true);
 restore.resolve({data:{session:session('A')},error:null});await flush();
 assert.equal(s.sesijaSada().user?.id,'A');
 assert.equal(s.sesijaSada().restoreUnknown,false);
});
test('an explicit sign-in choice retires an unresolved restore without accepting its late session',async()=>{
 const restore=deferred();const {s,auth,timers}=store({restore});s.inicijalizujSesiju();
 timers.find(t=>t.ms===8000).fn();
 s.continueToSignInAfterUnknown();
 assert.equal(s.sesijaSada().isLoaded,true);
 assert.equal(s.sesijaSada().restoreUnknown,false);
 restore.resolve({data:{session:session('A')},error:null});await flush();
 auth.listener('INITIAL_SESSION',session('A'));
 assert.equal(s.sesijaSada().user,null);
});
test('F-314: a late restore never overrides a newer Auth decision',async()=>{
 const restore=deferred();const {s,auth,timers}=store({restore});s.inicijalizujSesiju();
 timers.find(t=>t.ms===8000).fn();
 auth.listener('SIGNED_IN',session('B'));
 restore.resolve({data:{session:session('A')},error:null});await flush();
 assert.equal(s.sesijaSada().user?.id,'B');
});
test('an initial snapshot cannot replace a fresh sign-in or revive a signed-out account',async()=>{
 const restore=deferred(),{s,auth}=store({restore});s.inicijalizujSesiju();
 auth.listener('SIGNED_IN',session('B'));
 auth.listener('INITIAL_SESSION',session('A'));
 assert.equal(s.sesijaSada().user?.id,'B');
 auth.listener('INITIAL_SESSION',null);
 assert.equal(s.sesijaSada().user?.id,'B');
 auth.listener('SIGNED_OUT',null);
 auth.listener('INITIAL_SESSION',session('A'));
 restore.resolve({data:{session:session('A')},error:null});await flush();
 assert.equal(s.sesijaSada().user,null);
});
test('a late startup restriction cannot label a different account after its sign-out',async()=>{
 const restore=deferred();const {s,auth}=store({restore,restricted:true});s.inicijalizujSesiju();
 auth.listener('SIGNED_IN',session('A'));
 auth.listener('SIGNED_OUT',null);
 auth.listener('SIGNED_IN',session('B'));
 auth.listener('SIGNED_OUT',null);
 restore.resolve({data:{session:null},error:{code:'user_banned'}});await flush();
 assert.equal(s.sesijaSada().signOutReason,null,'the initial request belongs to the prior account epoch');
});
test('a late startup restriction still explains the original signed-out entry',async()=>{
 const restore=deferred();const {s,timers}=store({restore,restricted:true});s.inicijalizujSesiju();
 timers.find(t=>t.ms===8000).fn();
 restore.resolve({data:{session:null},error:{code:'user_banned'}});await flush();
 assert.equal(s.sesijaSada().signOutReason?.kind,'RESTRICTED_ACCOUNT');
});
test('the remaining readers use the subscription, not a 100 ms interval',()=>{
 for(const f of ['src/data/publicProfileEnrichment.ts','src/data/agreementClientService.ts']){
  const src=fs.readFileSync(path.join(ROOT,f),'utf8');
  assert.doesNotMatch(src,/setInterval\(/,f);
  assert.match(src,/onAccountChange\(\(\) => \{ if \(!/,f);
  assert.match(src,/unwatch\(\)/,f);
 }
});
