'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),crypto=require('node:crypto');
const here=__dirname,read=n=>fs.readFileSync(path.join(here,n),'utf8');
const preimages=JSON.parse(read('lab-preimages.json')).functions;
const beforeTaxonomy=preimages.find(f=>f.name==='taxonomy_scope_fit_v2').definition.replace('FUNCTION private.taxonomy_scope_fit_v2(', 'FUNCTION private.taxonomy_scope_fit_before_m02(');
const beforeFit=preimages.find(f=>f.name==='worker_need_fit_v1').definition.replace('FUNCTION private.worker_need_fit_v1(', 'FUNCTION private.worker_need_fit_before_m02(')
 .replaceAll('private.taxonomy_scope_fit_v2(', 'private.taxonomy_scope_fit_before_m02(');
const before=read('preflight.sql').replace(/^BEGIN READ ONLY;\n/,'').replace(/SELECT 'M02_NATIVE_MEASUREMENT_ONLY' AS status;\nCOMMIT;\n$/,'');
const fixture=read('measurement-fixture.sql').split('CREATE TEMP TABLE m02_bench_result')[0].replaceAll('1001','12001');
assert.ok(fixture.includes('generate_series(0,12001)'));
const core=read('asof-sources.sql')+'\n'+read('asof-taxonomy.sql');
const report=`BEGIN;
SET LOCAL statement_timeout='110s';
${before}
${beforeTaxonomy.trim().replace(/;$/,'')};
${beforeFit.trim().replace(/;$/,'')};
${core}
${fixture}
DO $measure$
DECLARE p record;t timestamptz;sample numeric;old_total numeric:=0;new_total numeric:=0;old_max numeric:=0;new_max numeric:=0;
 old_value jsonb;new_value jsonb;calls integer:=0;observations jsonb:='[]'::jsonb;
BEGIN
 FOR p IN SELECT a.n,a.worker_profile_id,f.first_refusal FROM m02_bench_accounts a CROSS JOIN(VALUES(false),(true)) f(first_refusal)
  WHERE a.n IN(1,2,6000,12000,12001) ORDER BY a.n,f.first_refusal LOOP
  t:=clock_timestamp();old_value:=private.worker_need_fit_before_m02(md5('m02-bench-need')::uuid,p.worker_profile_id,p.first_refusal);
  sample:=extract(epoch FROM clock_timestamp()-t)*1000;old_total:=old_total+sample;old_max:=greatest(old_max,sample);
  observations:=observations||jsonb_build_array(jsonb_build_object('position',p.n,'firstRefusal',p.first_refusal,'oldMs',sample));
  t:=clock_timestamp();new_value:=private.worker_need_fit_v1(md5('m02-bench-need')::uuid,p.worker_profile_id,p.first_refusal);
  sample:=extract(epoch FROM clock_timestamp()-t)*1000;new_total:=new_total+sample;new_max:=greatest(new_max,sample);
  observations:=jsonb_set(observations,ARRAY[(jsonb_array_length(observations)-1)::text],observations->(jsonb_array_length(observations)-1)||jsonb_build_object('newMs',sample));
  IF old_value IS DISTINCT FROM new_value THEN RAISE EXCEPTION 'M02_CURRENT_ADAPTER_PARITY_FAILED %',p.n;END IF;
  calls:=calls+1;
 END LOOP;
 RAISE EXCEPTION USING MESSAGE='M02_CURRENT_ADAPTER_MEASUREMENT_ROLLBACK:'||jsonb_build_object(
  'workers',12000,'scalarCalls',calls,'exactJsonMismatches',0,'originalTotalMs',old_total,'originalMaxMs',old_max,
  'currentTotalMs',new_total,'currentMaxMs',new_max,'observations',observations,
  'scope','NATIVE_CURRENT_TAXONOMY_ADAPTER_UNCHANGED_FIT_BODY','r13Qualified',false,'installation',false)::text;
END $measure$;
ROLLBACK;
`;
fs.writeFileSync(path.join(here,'native-current-adapter-12000-report.sql'),report);
fs.writeFileSync(path.join(here,'current-adapter-probe-manifest.json'),JSON.stringify({status:'ROLLBACK_ONLY_SOURCE_NOT_EXECUTED',workers:12000,
 scope:'Native current adapter planning/latency, independent old/new full fit JSON on five spread profiles and both refusal modes; no publication or provider execution',
 expected_result:'M02_CURRENT_ADAPTER_MEASUREMENT_ROLLBACK with metric JSON; expected diagnostic exception rolls back every fixture row and definition',
 source_sha256:crypto.createHash('sha256').update(core).digest('hex'),report_sha256:crypto.createHash('sha256').update(report).digest('hex')},null,2)+'\n');
console.log('Generated rollback-only 12k current-adapter latency/parity report.');
