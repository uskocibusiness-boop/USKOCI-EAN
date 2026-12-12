'use strict';
// Generate a separate explicitly LOCAL_ONLY entry. Never emulate a LAB marker.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),assert=require('node:assert/strict');
const here=__dirname,out=path.join(here,'local');fs.mkdirSync(out,{recursive:true});
const guard=`DO $target$ BEGIN
 IF current_setting('uskoci.r01.bootstrap',true) IS DISTINCT FROM 'LOCAL_ONLY'
  OR current_user<>'postgres' OR current_database()<>'postgres'
  OR inet_server_addr() IS NULL OR inet_server_addr() NOT IN('127.0.0.1'::inet,'::1'::inet)
  OR current_setting('server_version_num')::integer/10000<>17
  OR coalesce((SELECT rolsuper FROM pg_roles WHERE rolname=current_user),true)
 THEN RAISE EXCEPTION 'M02_CONCURRENCY_REQUIRES_LOCAL_ONLY_LOOPBACK_PG17_NOSUPERUSER'; END IF;
END $target$;`;
const files=['setup.sql','session-writer.sql','session-publication.sql','readback.sql','cleanup.sql'];
const digest=s=>crypto.createHash('sha256').update(s).digest('hex');
const manifest={scope:'LOCAL_NATIVE_CI_ONLY_NOT_HOSTED_LAB',guard:'LOCAL_ONLY connection GUC + SQL loopback + PostgreSQL17 + postgres database/user + NOSUPERUSER',
 concurrency:'Two independent psql sessions, started concurrently and both awaited; never concatenate writer then publication.',
 expected_exit_codes:{setup:0,writer:0,publication:0,readback:0,cleanup:0},
 required_psql_options:['-X','-v','ON_ERROR_STOP=1','-h','127.0.0.1'],
 connection_note:'For a Docker-mapped host port inet_server_addr may be a container address. Run psql inside that isolated Postgres container with -h 127.0.0.1, rather than weakening the SQL loopback guard.',
 files:[]};
for(const file of files){
 const source=fs.readFileSync(path.join(here,file),'utf8');
 const matches=source.match(/DO \$target\$[\s\S]*?END \$target\$;/g);assert.equal(matches?.length,1,file);
 let generated=source.replace(matches[0],guard);
 assert.equal(generated.replace(guard,matches[0]),source,'Only the execution guard is adapted');
 fs.writeFileSync(path.join(out,file),generated);
 manifest.files.push({name:file,hosted_source_sha256:digest(source),local_sha256:digest(generated),business_assertions_unchanged:true});
}
fs.writeFileSync(path.join(out,'manifest.json'),JSON.stringify(manifest,null,2)+'\n');
console.log('Generated LOCAL_ONLY guarded two-session probe; all MVCC assertions unchanged.');
