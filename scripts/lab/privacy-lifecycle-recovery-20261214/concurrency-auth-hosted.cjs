'use strict';
// A single explicitly owned LAB subject for the missing two-connection proof.
// Credential material stays in the supplied private scratch directory only.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {LAB_URL,LAB_PUBLIC_KEY}=require('../../build-contract.cjs');
const PROJECT='fvyqqudqvizjrxaflhex',ACCOUNT='00000000-0000-4000-8000-00000000fd05';
const SOURCE='c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c';
const demand=(ok,code)=>{if(!ok)throw Error(code);},quote=s=>"'"+String(s).replaceAll("'","''")+"'";
const save=(file,value)=>fs.writeFileSync(file,typeof value==='string'?value:JSON.stringify(value,null,2)+'\n',{mode:0o600});
async function main(){
 const action=process.argv[2],base=process.argv[3],repository=path.resolve(__dirname,'../../..');
 demand(['prepare','login','verify-closed'].includes(action)&&base&&path.isAbsolute(base),'AUTH_PROBE_ARGUMENTS_INVALID');
 const dir=path.resolve(base);demand(dir!==repository&&!dir.startsWith(repository+path.sep),'AUTH_PROBE_PRIVATE_DIRECTORY_REQUIRED');
 demand(LAB_URL===`https://${PROJECT}.supabase.co`,'AUTH_PROBE_WRONG_LAB');
 fs.mkdirSync(dir,{recursive:true,mode:0o700});
 const filename=path.join(dir,'credentials.json');
 if(action==='prepare'){
  demand(!fs.existsSync(filename),'AUTH_PROBE_EXISTING_FIXTURE_MUST_BE_RESUMED');
  const bcrypt=require(path.join(process.env.CODEX_PRIMARY_RUNTIME_NODE_MODULES,'bcryptjs'));
  const c={project:PROJECT,accountId:ACCOUNT,email:`lab-privacy-auth-race-${crypto.randomBytes(8).toString('hex')}@uskoci.invalid`,password:crypto.randomBytes(32).toString('base64url')};
  save(filename,c);
  save(path.join(dir,'seed.sql'),`-- PRIVATE ephemeral credential hash: never publish this file.
BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL lock_timeout='2s';
DO $guard$ BEGIN
 IF current_user<>'postgres' OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='${PROJECT}' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR private.closure_source_digest_v5()<>'${SOURCE}' OR private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.closure_erasure_binding_v5() IS NULL OR EXISTS(SELECT 1 FROM auth.users WHERE id='${ACCOUNT}')
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE account_id='${ACCOUNT}')
 THEN RAISE EXCEPTION 'PRIVACY_AUTH_PROBE_SEED_NOT_READY';END IF;END $guard$;
SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at,raw_app_meta_data,raw_user_meta_data,confirmation_token,recovery_token,email_change_token_new,email_change)
VALUES('00000000-0000-0000-0000-000000000000','${ACCOUNT}','authenticated','authenticated',${quote(c.email)},${quote(bcrypt.hashSync(c.password,12))},clock_timestamp(),clock_timestamp(),clock_timestamp(),'{"provider":"email","providers":["email"]}','{"full_name":"LAB Auth concurrency","adult_self_attested_v1":true}','','','','');
INSERT INTO auth.identities(user_id,provider_id,provider,identity_data,created_at,updated_at)
VALUES('${ACCOUNT}','${ACCOUNT}','email',jsonb_build_object('sub','${ACCOUNT}','email',${quote(c.email)},'email_verified',true,'phone_verified',false),clock_timestamp(),clock_timestamp());
SET CONSTRAINTS ALL IMMEDIATE;
SELECT jsonb_build_object('kind','OWNED_AUTH_PROBE_CREATED','accountId','${ACCOUNT}') AS evidence;
COMMIT;`);
  c.password='';return {kind:'PRIVATE_AUTH_PROBE_PREPARED',accountId:ACCOUNT,remoteExecuted:false};
 }
 const c=JSON.parse(fs.readFileSync(filename,'utf8'));
 demand(c.project===PROJECT&&c.accountId===ACCOUNT,'AUTH_PROBE_WRONG_PRIVATE_FIXTURE');
 try{
  const r=await fetch(LAB_URL+'/auth/v1/token?grant_type=password',{method:'POST',headers:{apikey:LAB_PUBLIC_KEY,'Content-Type':'application/json'},body:JSON.stringify({email:c.email,password:c.password}),signal:AbortSignal.timeout(15000)});
  const v=await r.json();
  if(action==='verify-closed'){
   demand(r.status===400&&v.error_code==='invalid_credentials'&&!v.access_token,'AUTH_PROBE_CLOSED_SIGNIN_NOT_DENIED');
   return {kind:'CLOSED_PASSWORD_AUTH_DENIED',accountId:ACCOUNT,httpStatus:r.status,errorCode:v.error_code,tokenReturned:false,observedAt:new Date().toISOString()};
  }
  demand(r.status===200&&v.user?.id===ACCOUNT&&typeof v.access_token==='string','AUTH_PROBE_SIGNIN_FAILED');
  const claims=JSON.parse(Buffer.from(v.access_token.split('.')[1],'base64url'));
  demand(claims.sub===ACCOUNT&&claims.iss===LAB_URL+'/auth/v1'&&typeof claims.session_id==='string','AUTH_PROBE_SESSION_MISMATCH');
  save(path.join(dir,'auth-session.json'),{accountId:ACCOUNT,sessionId:claims.session_id});
  return {kind:'OWNED_AUTH_SESSION_VERIFIED',accountId:ACCOUNT,sessionId:claims.session_id,observedAt:new Date().toISOString()};
 }finally{c.password='';}
}
main().then(result=>console.log(JSON.stringify(result))).catch(e=>{console.error(/^[A-Z0-9_]+$/.test(e.message)?e.message:'AUTH_PROBE_TRANSPORT_UNCONFIRMED');process.exitCode=1;});
