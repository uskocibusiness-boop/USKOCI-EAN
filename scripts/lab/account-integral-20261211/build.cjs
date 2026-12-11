'use strict';
// Offline composition of seven reviewed existing function bodies. No remote API,
// shell command, credentials, schema changes or historical migration rewriting.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');
const root = path.resolve(__dirname, '../../..');
const read = name => fs.readFileSync(path.join(root, name), 'utf8');
const digest = (name, value) => crypto.createHash(name).update(value).digest('hex');
const md5 = value => digest('md5', value);
const sha = value => digest('sha256', value);
const quote = value => `'${String(value).replaceAll("'", "''")}'`;
const json = value => `${quote(JSON.stringify(value))}::jsonb`;
const capture = JSON.parse(fs.readFileSync(path.join(__dirname, 'lab-preimage.json'), 'utf8'));
const sources = [
  ['public.rpc_get_public_profile(uuid)', 'scripts/sql/wi55_account_completed_count_candidate.sql', 'f5a223892782370b4ec7a12fb9e23b62'],
  ['private.notification_preferences_settings(public.notification_preferences)', 'scripts/sql/wi62_notification_urgent_setting_retirement_20261211.candidate.sql', '51c731afd61aed8763a63bc76e066ca4'],
  ['public.rpc_get_notification_preferences(uuid,text)', 'scripts/sql/wi62_notification_urgent_setting_retirement_20261211.candidate.sql', 'b570dbca6e672ee84d924d1758fd364a'],
  ['public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)', 'scripts/sql/wi62_notification_urgent_setting_retirement_20261211.candidate.sql', '1041ac6af62d8ca57ccdc4f83fad7530'],
  ['public.rpc_cancel_agreement(uuid,text)', 'scripts/sql/o35_unilateral_reason_exception_20261211.candidate.sql', '34a748acb3d86906b2b9ea3a4efe528e'],
  ['public.rpc_agreement_mutual_cancel_v1(uuid)', 'scripts/sql/o35_unilateral_reason_exception_20261211.candidate.sql', '28688e5ed9944d815d778d404be71d8b'],
  ['public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)', 'scripts/sql/o35_exact_proposal_replay.candidate.sql', 'ee53213e413d23d54e2a9bcd81b622be'],
];
// Explicit, reviewed source bytes. Updating a candidate requires a new review;
// generation never silently rebases the captured LAB definition onto new code.
const pins = JSON.parse(fs.readFileSync(path.join(__dirname, 'source-pins.json'), 'utf8'));
assert.equal(capture.projectRef, 'fvyqqudqvizjrxaflhex');
assert.equal(capture.functions.length, 11);
assert.equal(new Set(capture.functions.map(f => f.signature)).size, 11);
for (const [name, expected] of Object.entries(pins)) assert.equal(sha(read(name)), expected, `SOURCE_CHANGED: ${name}`);
const originals = new Map(capture.functions.map(f => [f.signature, f]));
for (const f of capture.functions) {
  assert.equal(f.exists, true, `MISSING_FUNCTION: ${f.signature}`);
  assert.equal(md5(f.definition), f.definitionMd5, `CAPTURE_DEFINITION_CHANGED: ${f.signature}`);
  assert.equal(f.owner, 'postgres');
}
function parts(definition) {
  const match = /\bAS (\$[a-z_]*\$)([\s\S]*)\1\s*;?\s*$/i.exec(definition);
  assert.ok(match, 'Complete dollar-quoted function definition is required');
  const offset = match.index + match[0].indexOf(match[2]);
  return { body: match[2], before: definition.slice(0, offset), after: definition.slice(offset + match[2].length) };
}
function candidateBody(signature, file) {
  const name = signature.split('(')[0].replaceAll('.', '\\.');
  const expression = new RegExp(`create or replace function ${name}\\([^]*?\\bas (\\$[a-z_]*\\$)([^]*?)\\1`, 'gi');
  const matches = [...read(file).matchAll(expression)];
  assert.equal(matches.length, 1, `Exactly one complete source body: ${signature}`);
  return matches[0][2];
}
const changed = sources.map(([signature, file, expected]) => {
  const pre = originals.get(signature);
  assert.ok(pre, signature);
  assert.equal(pre.definitionMd5, expected, `UNREVIEWED_LAB_PREIMAGE: ${signature}`);
  const original = parts(pre.definition);
  assert.equal(md5(original.body), pre.sourceMd5, `CAPTURE_BODY_CHANGED: ${signature}`);
  const body = candidateBody(signature, file);
  assert.notEqual(body, original.body, `ALREADY_INSTALLED: ${signature}`);
  // Retain native canonical argument/result/options exactly. Only the reviewed
  // body changes; ACL, owner, security, volatility and wrappers are untouched.
  const definition = original.before + body + original.after;
  return { signature, file, pre, post: { ...pre, definition, definitionMd5: md5(definition), sourceMd5: md5(body) } };
});
const metadata = f => Object.fromEntries(['signature', 'definitionMd5', 'sourceMd5', 'owner', 'acl',
  'securityDefiner', 'config', 'volatility', 'kind', 'resultType'].map(key => [key, f[key]]));
const sort = a => [...a].sort((a, b) => a.signature < b.signature ? -1 : a.signature > b.signature ? 1 : 0);
const before = sort(capture.functions.map(metadata));
const posts = new Map(changed.map(f => [f.signature, f.post]));
const after = sort(capture.functions.map(f => metadata(posts.get(f.signature) ?? f)));
const signatures = capture.functions.map(f => quote(f.signature)).join(',');
const catalog = `(SELECT jsonb_agg(jsonb_build_object(
 'signature', s.signature,
 'definitionMd5', md5(pg_get_functiondef(p.oid)), 'sourceMd5', md5(p.prosrc),
 'owner', pg_get_userbyid(p.proowner), 'acl', p.proacl::text,
 'securityDefiner', p.prosecdef, 'config', p.proconfig, 'volatility', p.provolatile,
 'kind', p.prokind, 'resultType', pg_get_function_result(p.oid)
) ORDER BY s.signature COLLATE "C")
 FROM unnest(ARRAY[${signatures}]::text[]) s(signature)
 JOIN pg_proc p ON p.oid=to_regprocedure(s.signature))`;
// Identity text comes from the complete captured input, including qualified
// composite arguments, rather than search_path-dependent regprocedure display.
const qualifiedCatalog = catalog;
const changedIds = changed.map(f => `${quote(f.signature)}::regprocedure`).join(',');
const untouched = `(SELECT md5(coalesce(jsonb_agg(jsonb_build_object(
  'schema',n.nspname,'name',p.proname,'args',oidvectortypes(p.proargtypes),
  'definition',pg_get_functiondef(p.oid),'owner',pg_get_userbyid(p.proowner),
  'acl',p.proacl::text) ORDER BY n.nspname COLLATE "C",p.proname COLLATE "C",oidvectortypes(p.proargtypes) COLLATE "C")::text,''))
 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
 WHERE n.nspname IN ('public','private') AND p.prokind IN ('f','p')
   AND p.oid <> ALL(ARRAY[${changedIds}]::oid[]))`;
const bindings = `jsonb_build_object('closure',private.closure_binding_v5(),
 'erasure',private.closure_erasure_binding_v5(),'export',private.data_export_policy_binding(),
 'retention',private.retention_execution_binding())`;
const closed = json({ closure: null, erasure: null, export: null, retention: null });
const target = `
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_WRONG_TARGET' USING ERRCODE='55000'; END IF;
`;
const qualificationOnly = `
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
  OR EXISTS(SELECT 1 FROM net.http_request_queue) OR ${bindings} IS DISTINCT FROM ${closed}
  OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5) THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_REQUIRES_EMPTY_UNQUALIFIED_LAB' USING ERRCODE='55000'; END IF;
`;
function state(installed) {
  return `IF ${qualifiedCatalog} IS DISTINCT FROM ${json(installed ? after : before)} THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_${installed ? 'POSTIMAGE' : 'PREIMAGE'}_DRIFT' USING ERRCODE='55000'; END IF;`;
}
const header = `-- Generated offline by scripts/lab/account-integral-20261211/build.cjs.
-- LAB ONLY fvyqqudqvizjrxaflhex: WI55 account count, WI62 preferences, O35 reason/replay.
-- Seven complete existing definitions; four unchanged public/private contract guards.
-- No new schema, ACL, provider calls, budget, Cron, R10 seal or user-data migration.
-- The three approved empty-LAB runtime Cron jobs remain active and unchanged.
`;
const settings = `SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
SET LOCAL timezone='UTC';
SET LOCAL search_path=pg_catalog,public;`;
const definition = f => f.definition.trimEnd().replace(/;$/, '') + ';\n';
const replacements = installed => changed.map(f => definition(installed ? f.post : f.pre)).join('\n');
const captureState = `SELECT set_config('uskoci.account_integral_untouched',${untouched},true),
 set_config('uskoci.account_integral_schema',private.closure_schema_digest_v5_139(),true);`;
const preserve = `
 IF ${untouched} IS DISTINCT FROM current_setting('uskoci.account_integral_untouched')
  OR private.closure_schema_digest_v5_139() IS DISTINCT FROM current_setting('uskoci.account_integral_schema') THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_UNRELATED_STATE_DRIFT' USING ERRCODE='55000'; END IF;
`;
function transaction(installed) {
  return `${header}BEGIN;\n${settings}
DO $preflight$ BEGIN ${target}${qualificationOnly}${state(!installed)} END $preflight$;
${captureState}
${replacements(installed)}
DO $postflight$ BEGIN ${target}${qualificationOnly}${state(installed)}${preserve} END $postflight$;
COMMIT;\n`;
}
const result = `jsonb_build_object('status','LAB_ACCOUNT_INTEGRAL_INSTALLED','functions',${qualifiedCatalog},
 'authUsers',(SELECT count(*) FROM auth.users),'storageObjects',(SELECT count(*) FROM storage.objects),
 'networkQueue',(SELECT count(*) FROM net.http_request_queue),'privacyBindings',${bindings},
 'sourceDigest',private.closure_source_digest_v5(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),
 'paidProviderCalls',0,'qualification','SQL_ONLY_NOT_DEVICE_OR_PROVIDER')`;
const output = {
  'preflight.sql': `${header}BEGIN READ ONLY;\n${settings}\nDO $preflight$ BEGIN ${target}${qualificationOnly}${state(false)} END $preflight$;\nSELECT 'LAB_ACCOUNT_PREFLIGHT_OK' AS status;\nCOMMIT;\n`,
  'forward.sql': transaction(true),
  'rollback.sql': transaction(false),
  'readback.sql': `${header}BEGIN READ ONLY;\n${settings}\nDO $readback$ BEGIN ${target}${state(true)} END $readback$;\nSELECT ${result} AS account_integral_readback;\nCOMMIT;\n`,
};
const behaviorPath = path.join(__dirname, 'behavioral-probe.sql');
if (fs.existsSync(behaviorPath)) {
  output['native-rollback-probe.sql'] = `${header}BEGIN;\n${settings}
DO $preflight$ BEGIN ${target}${qualificationOnly}${state(false)} END $preflight$;
${captureState}
${replacements(true)}
DO $installed$ BEGIN ${state(true)}${preserve} END $installed$;
SAVEPOINT account_integral_fixtures;
${fs.readFileSync(behaviorPath, 'utf8')}
ROLLBACK TO SAVEPOINT account_integral_fixtures;
DO $fixtures_discarded$ BEGIN ${qualificationOnly}${state(true)}${preserve} END $fixtures_discarded$;
${replacements(false)}
DO $restored$ BEGIN ${state(false)}${preserve} END $restored$;
SELECT 'LAB_ACCOUNT_NATIVE_BEHAVIOR_AND_EXACT_ROLLBACK_OK' AS status;
ROLLBACK;\n`;
}
for (const [name, value] of Object.entries(output)) fs.writeFileSync(path.join(__dirname, name), value);
const inputs = ['scripts/lab/account-integral-20261211/build.cjs', 'scripts/lab/account-integral-20261211/lab-preimage.json',
  'scripts/lab/account-integral-20261211/source-pins.json', ...new Set(sources.map(s => s[1]))];
if (fs.existsSync(behaviorPath)) inputs.push('scripts/lab/account-integral-20261211/behavioral-probe.sql');
const manifest = { projectRef: capture.projectRef, capturedAt: capture.capturedAt, changedFunctions: changed.length,
  unchangedGuards: capture.functions.length - changed.length, scope: 'EXISTING_FUNCTION_BODIES_ONLY',
  emptyLabRollbackOnly: true, routines: changed.map(f => ({ signature: f.signature, source: f.file, pre: metadata(f.pre), post: metadata(f.post) })),
  inputs: Object.fromEntries(inputs.map(f => [f, sha(read(f))])),
  artifacts: Object.fromEntries(Object.entries(output).map(([name, value]) => [name, sha(value)])) };
fs.writeFileSync(path.join(__dirname, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
console.log(JSON.stringify({ changed: changed.length, unchanged: capture.functions.length - changed.length, artifacts: manifest.artifacts }, null, 2));
