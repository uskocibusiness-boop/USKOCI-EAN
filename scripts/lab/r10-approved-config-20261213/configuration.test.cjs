'use strict';

// DRAFT_NOT_QUALIFIED: regenerate the exact native797 source-contract and SQL
// only after the new native R10 successor qualification. This draft is not a PASS.
// Full 797 relational fixture; this is not native PG17, hosted activation or
// a concurrent multi-session MVCC claim. No business function is replaced to
// admit configuration. The STRICT negative control restores the exact source.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { execFileSync } = require('node:child_process');
const { statements } = require('../need-retention-20261213/fixtures/database.cjs');
const { prepareDatabase } = require('../legal-consent-retention-20261213/fixture.cjs');
const root = path.resolve(__dirname, '../../..');
const read = name => fs.readFileSync(path.join(__dirname, name), 'utf8');
const sha = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const input = JSON.parse(read('approved-policy-input.json'));
const legalConsentExecution = Object.freeze({schemaVersion:1,adapterVersion:'R53_LEGAL_CONSENT_CLOSED_V1',
  dataset:'LEGAL_CONSENT_CLOSED',dataClass:'LEGAL_CONSENT',action:'DELETE',
  trigger:'CONFIRMED_ACCOUNT_CLOSED',calendarYears:3,calendarZone:'UTC'});
const contract = JSON.parse(read('source-contract.json'));
const manifest = JSON.parse(read('manifest.json'));
const proof = { status:'RUNNING', scope:'SCOPED_FULL_797_PGLITE_CONFIGURATION_ONLY',
  runtimeSourceCommit:input.sourceCommit, configurationBaseCommit:input.configurationBaseCommit,
  manifestSha256:sha(read('manifest.json')), negativeControls:[], cases:[],
  hostedCalls:0, nativeConcurrentProof:false, lostOriginalLogBytesReconstructed:false };
const versionGuard = "current_setting('server_version_num')::integer/10000<>17";

function localSQL(source, version) {
  assert.equal(source.split(versionGuard).length-1, 1, 'one explicit PG17 target seam only');
  return source.replace(versionGuard, `current_setting('server_version_num')::integer/10000<>${Math.floor(Number(version)/10000)}`);
}

function transactionBody(source) {
  const parts = statements(source);
  assert.equal(parts[0], 'BEGIN ISOLATION LEVEL READ COMMITTED;');
  assert.equal(parts.at(-1), 'COMMIT;');
  return parts.slice(1,-1).join('\n');
}

test('approved R53/O10 configuration keeps exact source, real legal inputs and guarded recovery', async t => {
  execFileSync('python', [path.join(__dirname,'build.py'),'--check'], {cwd:root,stdio:'pipe'});
  for (const [name, hash] of Object.entries(manifest.files)) assert.equal(sha(read(name)), hash);
  const nativeBytes = fs.readFileSync(path.join(root,contract.artifact));
  assert.equal(sha(nativeBytes), contract.artifactSha256);
  assert.deepEqual(input.execution.legalConsent,legalConsentExecution);
  const { db } = await prepareDatabase(true,{combined:true});
  const execute = async sql => {
    try { return await db.exec(sql); }
    catch (error) { throw Object.assign(new Error(`${error.code || 'SQL'}: ${error.message}`),{code:error.code}); }
  };
  const query = async (sql, values) => {
    try { return (await db.query(sql, values)).rows; }
    catch (error) { throw Object.assign(new Error(`${error.code || 'SQL'}: ${error.message}`),{code:error.code}); }
  };
  const one = async (sql, values) => (await query(sql,values))[0];
  const metadata = () => query(`SELECT n.nspname||'.'||p.proname name,pg_get_function_identity_arguments(p.oid) args,
    pg_get_functiondef(p.oid) definition,pg_get_userbyid(p.proowner) owner,p.proacl::text acl
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname IN ('public','private','rls_private') ORDER BY 1,2`);
  const rejected = async (label, sql, expected, rollback=true) => {
    let observed;
    await assert.rejects(async () => { try { await execute(sql); } catch (error) { observed=error;throw error; } }, expected);
    if (rollback) await execute('ROLLBACK;');
    proof.negativeControls.push({label,code:observed.code,message:observed.message,status:'REJECTED'});
  };
  try {
    const version = (await one("SELECT current_setting('server_version_num') value")).value;
    proof.localPostgresVersion=version;
    const sql = Object.fromEntries(Object.keys(manifest.files).map(name=>[name,localSQL(read(name),version)]));
    await execute(`CREATE SCHEMA uskoci_lab;CREATE TABLE uskoci_lab.environment_marker(project_ref text,purpose text);
      INSERT INTO uskoci_lab.environment_marker VALUES('fvyqqudqvizjrxaflhex','ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION');`);
    const originalMetadata = await metadata();
    assert.equal(originalMetadata.length,797);

    await t.test('target, R53, canonical inventory, catalog, full definition and ACL admission reject drift', async () => {
      if (Math.floor(Number(version)/10000)!==17) await rejected('unmodified PG17 target rejected on local platform',read('preflight.sql'),/R10_CONFIG_WRONG_TARGET/);
      await rejected('missing real R53 documents',sql['preflight.sql'],/R10_CONFIG_APPROVED_LEGAL_SOURCE_REQUIRED/);
      const observed = JSON.parse(fs.readFileSync(path.join(root,'docs/plan/proofs/remote-owner-source-reconciliation-20261213/readback-normalized.json')));
      for (const document of input.documents) {
        const recorded=observed.legalDocuments.find(d=>d.kind===document.documentKind);
        assert.equal(recorded.contentSha256,document.contentSha256);
        await query(`INSERT INTO private.legal_document_versions(id,document_kind,version_label,content_sha256,public_url,
          published_at,effective_at,is_active) VALUES($1,$2,$3,$4,$5,$6,$7,true)`,
        [document.id,document.documentKind,document.versionLabel,document.contentSha256,document.publicUrl,recorded.publishedAt,recorded.effectiveAt]);
      }
      await execute("UPDATE uskoci_lab.environment_marker SET project_ref='wrong';");
      await rejected('wrong project marker',sql['preflight.sql'],/R10_CONFIG_WRONG_TARGET/);
      await execute("UPDATE uskoci_lab.environment_marker SET project_ref='fvyqqudqvizjrxaflhex';");
      const privacy=input.documents.find(d=>d.documentKind==='PRIVACY');
      await query("UPDATE private.legal_document_versions SET content_sha256=repeat('a',64) WHERE id=$1",[privacy.id]);
      await rejected('wrong privacy content bytes',sql['preflight.sql'],/R10_CONFIG_APPROVED_LEGAL_SOURCE_REQUIRED/);
      await query('UPDATE private.legal_document_versions SET content_sha256=$2 WHERE id=$1',[privacy.id,privacy.contentSha256]);
      const auditSignature='private.audit_marketplace(uuid,text,text,uuid,integer,jsonb)';
      const auditBefore=(await one('SELECT pg_get_functiondef($1::regprocedure) definition',[auditSignature])).definition;
      await execute(`ALTER FUNCTION ${auditSignature} STRICT;`);
      await rejected('STRICT leaves body census intact but fails full definition',sql['preflight.sql'],/R10_CONFIG_FUNCTION_METADATA_DRIFT/);
      await execute(`ALTER FUNCTION ${auditSignature} CALLED ON NULL INPUT;`);
      assert.equal((await one('SELECT pg_get_functiondef($1::regprocedure) definition',[auditSignature])).definition,auditBefore);
      await execute(`GRANT EXECUTE ON FUNCTION ${auditSignature} TO anon;`);
      await rejected('unexpected execute ACL',sql['preflight.sql'],/R10_CONFIG_FUNCTION_METADATA_DRIFT/);
      await execute(`REVOKE EXECUTE ON FUNCTION ${auditSignature} FROM anon;`);
      const originalCatalog=contract.closureCatalog.find(c=>c.data_class==='COMMAND_LEDGERS');
      await execute("UPDATE private.closure_dataset_catalog_v5 SET relations=relations[1:1] WHERE data_class='COMMAND_LEDGERS';");
      await rejected('closure reference catalog drift',sql['preflight.sql'],/R10_CONFIG_CATALOG_DRIFT/);
      await query("UPDATE private.closure_dataset_catalog_v5 SET relations=$1 WHERE data_class='COMMAND_LEDGERS'",[originalCatalog.relations]);
      await execute("INSERT INTO private.retention_data_classes(code,description,required,active,updated_at) VALUES('AI_VOLATILE','different reference',true,true,clock_timestamp());");
      await rejected('partial or different reference inventory',sql['preflight.sql'],/R10_CONFIG_REFERENCE_INVENTORY_DRIFT/);
      await execute('DELETE FROM private.retention_data_classes;');
      await execute(sql['preflight.sql']);
      assert.deepEqual(await metadata(),originalMetadata);
      proof.cases.push({name:'exact source and authority admission',status:'PASS'});
    });

    let legalBefore, classesBefore;
    await t.test('publish exact approved policy over canonical15 without changing reference timestamps or runtime', async () => {
      for (const rule of input.rules) await query(`INSERT INTO private.retention_data_classes(code,description,required,active,updated_at)
        VALUES($1,$2,true,true,'2026-12-13T22:16:46.633879Z')`,[rule.code,rule.description]);
      classesBefore=await query('SELECT * FROM private.retention_data_classes ORDER BY code');
      legalBefore=await query('SELECT * FROM private.legal_document_versions ORDER BY id');
      const result=await execute(sql['forward.review.sql']);
      const observed=result.flatMap(x=>x.rows||[]).find(x=>x.readback)?.readback;
      assert.equal(observed.transactionIsolation,'read committed');
      assert.deepEqual([observed.classCount,observed.policyCount,observed.ruleCount],[15,1,15]);
      assert.deepEqual([observed.exportBinding,observed.aiBinding,observed.needBinding,observed.legalConsentBinding,observed.legacyClosureBinding,observed.erasureBinding,observed.sourceReady],[true,true,true,true,false,false,false]);
      assert.deepEqual([observed.sourceAttestations,observed.erasureAttestations,observed.processorMapSets,observed.legalAcceptances],[0,0,0,0]);
      const values=await one(`SELECT (private.retention_execution_binding()->>'retentionSeconds')::integer ai,
        (private.retention_need_binding()->>'retentionSeconds')::integer need,
        private.retention_legal_consent_binding()->>'dataset' consentDataset,
        (private.retention_legal_consent_binding()->>'calendarYears')::integer consentYears,
        private.retention_legal_consent_binding()->>'calendarZone' consentZone,
        private.retention_legal_consent_binding()->>'policyId' consentPolicy,
        (private.data_export_policy_binding()->'delivery'->>'artifactLifetimeSeconds')::integer artifact,
        (private.data_export_policy_binding()->'delivery'->>'snapshotLifetimeSeconds')::integer snapshot,
        (private.data_export_policy_binding()->'delivery'->>'downloadLifetimeSeconds')::integer download,
        jsonb_array_length(private.data_export_policy_binding()->'delivery'->'datasets') datasets,
        private.claim_retention_job(NULL) claim`);
      assert.deepEqual(values,{ai:2592000,need:2592000,consentdataset:'LEGAL_CONSENT_CLOSED',consentyears:3,
        consentzone:'UTC',consentpolicy:input.policyId,artifact:604800,snapshot:604800,download:300,datasets:78,
        claim:{kind:'NOT_READY',code:'SOURCE_NOT_READY'}});
      assert.deepEqual((await one('SELECT retention_execution->\'legalConsent\' value FROM private.retention_policy_sets WHERE id=$1',[input.policyId])).value,legalConsentExecution);
      await execute(sql['readback.sql']);
      assert.deepEqual(await query('SELECT * FROM private.retention_data_classes ORDER BY code'),classesBefore);
      assert.deepEqual(await query('SELECT * FROM private.legal_document_versions ORDER BY id'),legalBefore);
      assert.deepEqual(await metadata(),originalMetadata);
      proof.cases.push({name:'actual publication and binding',status:'PASS',readback:observed,values});
    });

    await t.test('duplicate publication and validly hashed overlong export lifetime are rejected', async () => {
      await rejected('duplicate publication',sql['forward.review.sql'],/R10_CONFIG_EMPTY_POLICY_REQUIRED/);
      const before=(await one('SELECT export_delivery FROM private.retention_policy_sets WHERE id=$1',[input.policyId])).export_delivery;
      await execute(`UPDATE private.retention_policy_sets SET export_delivery=jsonb_set(export_delivery-'contentSha256','{artifactLifetimeSeconds}','604801'::jsonb);
        UPDATE private.retention_policy_sets SET export_delivery=export_delivery||jsonb_build_object('contentSha256',encode(extensions.digest(convert_to(export_delivery::text,'UTF8'),'sha256'),'hex'));`);
      assert.equal((await one('SELECT private.data_export_policy_binding() binding')).binding,null);
      await rejected('overlong artifact lifetime despite recomputed content hash',sql['readback.sql'],/R10_CONFIG_POLICY_DRIFT/);
      await query('UPDATE private.retention_policy_sets SET export_delivery=$1::jsonb WHERE id=$2',[JSON.stringify(before),input.policyId]);
      await execute(sql['readback.sql']);
      proof.cases.push({name:'duplicate and policy drift',status:'PASS'});
    });

    await t.test('validly hashed legal-consent drift cannot create a binding', async () => {
      const before=(await one('SELECT retention_execution FROM private.retention_policy_sets WHERE id=$1',[input.policyId])).retention_execution;
      const binding=(await one('SELECT private.retention_legal_consent_binding() binding')).binding;
      assert.ok(binding);
      const controls=[
        ['different calendar period',{...legalConsentExecution,calendarYears:2}],
        ['different calendar zone',{...legalConsentExecution,calendarZone:'Europe/Belgrade'}],
        ['missing legal-consent adapter',null],
        ['additional unapproved adapter field',{...legalConsentExecution,retentionSeconds:94608000}],
      ];
      for (const [label,adapter] of controls) {
        const changed=JSON.parse(JSON.stringify(before));
        delete changed.contentSha256;delete changed.legalConsent;
        if (adapter!==null) changed.legalConsent=adapter;
        try {
          await query('UPDATE private.retention_policy_sets SET retention_execution=$1::jsonb WHERE id=$2',[JSON.stringify(changed),input.policyId]);
          await query(`UPDATE private.retention_policy_sets SET retention_execution=retention_execution||
            jsonb_build_object('contentSha256',encode(extensions.digest(convert_to(retention_execution::text,'UTF8'),'sha256'),'hex'))
            WHERE id=$1`,[input.policyId]);
          assert.equal((await one(`SELECT retention_execution->>'contentSha256'=
            encode(extensions.digest(convert_to((retention_execution-'contentSha256')::text,'UTF8'),'sha256'),'hex') valid
            FROM private.retention_policy_sets WHERE id=$1`,[input.policyId])).valid,true);
          assert.equal((await one('SELECT private.retention_legal_consent_binding() binding')).binding,null);
          await rejected(label+' despite recomputed content hash',sql['readback.sql'],/R10_CONFIG_POLICY_DRIFT/);
        } finally {
          await query('UPDATE private.retention_policy_sets SET retention_execution=$1::jsonb WHERE id=$2',[JSON.stringify(before),input.policyId]);
        }
        assert.deepEqual((await one('SELECT private.retention_legal_consent_binding() binding')).binding,binding);
        await execute(sql['readback.sql']);
      }
      assert.deepEqual(await metadata(),originalMetadata);
      proof.cases.push({name:'legal-consent exact contract and restored binding',status:'PASS',negativeCases:controls.length});
    });

    await t.test('actual export request prevents retirement; unused retirement is explicit RC and preserves history', async () => {
      await execute('BEGIN ISOLATION LEVEL READ COMMITTED;');
      await execute(fs.readFileSync(path.join(root,'scripts/lab/need-retention-20261213/fixtures/scenario-setup.sql'),'utf8'));
      const actor='00000000-0000-4000-8000-000000009501';
      await query('SELECT pg_temp.o10_account($1::uuid)',[actor]);
      const receipt=(await one("SELECT public.rpc_request_data_export('R10_CONFIG_REAL_REQUEST_20261213') receipt")).receipt;
      assert.equal(receipt.status,'REQUESTED');
      assert.equal(receipt.idempotentReplay,false);
      await execute('SAVEPOINT reject_retire;');
      await rejected('real accepted export request requires successor',transactionBody(sql['retire-unused.review.sql']),/R10_CONFIG_ALREADY_USED_REQUIRES_SUCCESSOR/,false);
      await execute('ROLLBACK TO SAVEPOINT reject_retire;');
      assert.equal(Number((await one('SELECT count(*) count FROM private.retention_policy_sets WHERE retired_at IS NULL')).count),1);
      await execute('ROLLBACK;');
      assert.equal(Number((await one('SELECT count(*) count FROM public.data_export_requests')).count),0);
      const retirement=sql['retire-unused.review.sql'];
      assert.match(retirement,/BEGIN ISOLATION LEVEL READ COMMITTED;/);
      assert.equal((retirement.match(/LOCK TABLE public\.data_export_requests /g)||[]).length,1);
      assert.match(retirement,/LOCK TABLE public\.data_export_requests IN ACCESS EXCLUSIVE MODE;/);
      assert.ok(retirement.indexOf('LOCK TABLE public.data_export_requests IN ACCESS EXCLUSIVE MODE;')<retirement.indexOf("IF EXISTS(SELECT 1 FROM public.data_export_requests)"));
      await execute("SET default_transaction_isolation='serializable';");
      const result=await execute(retirement);
      const observed=result.flatMap(x=>x.rows||[]).find(x=>x.readback)?.readback;
      await execute("SET default_transaction_isolation='read committed';");
      assert.equal(observed.transactionIsolation,'read committed','candidate overrides a different session default');
      assert.deepEqual([observed.classCount,observed.policyCount,observed.ruleCount,observed.activePolicies],[15,1,15,0]);
      assert.deepEqual([observed.exportBinding,observed.aiBinding,observed.needBinding,observed.legalConsentBinding,observed.legacyClosureBinding,observed.erasureBinding,observed.sourceReady],[false,false,false,false,false,false,false]);
      assert.deepEqual(await query('SELECT * FROM private.retention_data_classes ORDER BY code'),classesBefore);
      assert.deepEqual(await query('SELECT * FROM private.legal_document_versions ORDER BY id'),legalBefore);
      assert.deepEqual(await metadata(),originalMetadata);
      const audit=await query(`SELECT event_type,count(*)::integer count FROM private.marketplace_audit_log
        WHERE entity_id=$1 GROUP BY event_type ORDER BY event_type`,[input.policyId]);
      assert.deepEqual(audit,[{event_type:'RETENTION_POLICY_PUBLISHED',count:1},{event_type:'RETENTION_POLICY_RETIRED_UNUSED',count:1}]);
      proof.cases.push({name:'real request denial and unused retirement',status:'PASS',requestWasAccepted:true,requestFixtureRolledBack:true,readback:observed,audit});
    });
    assert.equal(proof.cases.length,5);
    proof.status='PASS_SCOPED_FULL_797_PGLITE_CONFIGURATION';
  } finally {
    if (proof.status==='RUNNING') proof.status='FAILED_OR_INCOMPLETE';
    if (process.env.USKOCI_R10_CONFIG_PROOF) fs.writeFileSync(process.env.USKOCI_R10_CONFIG_PROOF,JSON.stringify(proof,null,2)+'\n');
    await db.close();
  }
});
