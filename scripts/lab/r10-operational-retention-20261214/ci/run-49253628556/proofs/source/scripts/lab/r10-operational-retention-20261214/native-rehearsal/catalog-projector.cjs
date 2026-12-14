'use strict';
// Pure full-catalog projection. The reviewed delta is independently harvested
// from the eighteen reviewed sources; an observed native postimage is never an expectation.
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { canonical, digest, identity } = require('../../need-retention-20261213/fixtures/catalog-projector.cjs');
const { SQL_SHA, PROVENANCE_SHA } = require('./source-inputs.cjs');
const APP = new Set(['public', 'private', 'rls_private']);
const SECTIONS = ['constraints', 'indexes', 'policies', 'triggers'];
const COLUMNS={'private.retention_jobs':['media_relation','media_asset_id']};
const NULLABLE=['public.marketplace_responses','public.marketplace_response_versions'];
const EXPECTED_SECTIONS={
  "constraints": [
    "private.retention_jobs.retention_jobs_account_agreement_key",
    "private.retention_jobs.retention_jobs_attempt_number_check",
    "private.retention_jobs.retention_jobs_dataset_check",
    "private.retention_jobs.retention_jobs_last_code_check",
    "private.retention_jobs.retention_jobs_media_subject_key",
    "private.retention_jobs.retention_jobs_mutation_certificate_check",
    "private.retention_jobs.retention_jobs_subject_check",
    "public.notification_push_attempts.push_single_target_shape_v1"
  ],
  "indexes": [
    "private.agreement_photo_uploads_v5.agreement_photo_unfinished_retention_idx",
    "private.agreement_voice_uploads_v1.agreement_voice_unfinished_retention_idx",
    "private.group_media_uploads_v5.group_media_unfinished_retention_idx",
    "private.marketplace_audit_log.retention_operational_audit_created_idx",
    "private.owned_media_assets.owned_media_unfinished_retention_idx",
    "private.retention_jobs.retention_jobs_account_agreement_key",
    "private.retention_jobs.retention_jobs_media_subject_key",
    "private.retention_jobs.retention_upload_retired_path_idx",
    "private.support_operator_audit_v5.retention_operational_access_created_idx",
    "public.notification_deliveries.retention_operational_delivery_created_idx",
    "public.notification_push_attempts.retention_operational_push_created_idx"
  ],
  "policies": [],
  "triggers": [
    "private.agreement_location_points.retention_core_source_fence",
    "private.agreement_media_snapshots_v5.retention_core_source_fence",
    "private.agreement_personal_periods.retention_core_source_fence",
    "private.agreement_photo_uploads_v5.retention_upload_agreement_photo_row_fence",
    "private.agreement_voice_uploads_v1.retention_upload_agreement_voice_row_fence",
    "private.group_media_uploads_v5.retention_upload_group_row_fence",
    "private.media_evidence_refs_v5.retention_core_source_fence",
    "private.owned_media_assets.retention_upload_owned_row_fence",
    "private.response_application_snapshots.retention_core_source_fence",
    "private.response_submit_commands.retention_core_source_fence",
    "private.worker_calendar_events.retention_core_source_fence",
    "public.access_grants.retention_core_source_fence",
    "public.agreement_change_proposals.retention_core_source_fence",
    "public.agreement_execution.retention_core_source_fence",
    "public.agreement_versions.retention_core_source_fence",
    "public.marketplace_response_versions.retention_core_source_fence",
    "public.marketplace_responses.retention_core_source_fence"
  ]
};
const clone = value => JSON.parse(JSON.stringify(value));
const md5 = value => crypto.createHash('md5').update(value).digest('hex');
const compare = (a, b) => a < b ? -1 : a > b ? 1 : 0;
const sort = (section, rows) => rows.sort((a, b) => compare(identity(section, a), identity(section, b)));
const index = (section, rows) => {
  const out = new Map(rows.map(row => [identity(section, row), row]));
  assert.equal(out.size, rows.length, 'unique ' + section); return out;
};

function validateDelta(delta, input) {
  assert.equal(delta.schemaVersion, 'USKOCI_OPERATIONAL_RETENTION_CATALOG_DELTA_V1');
  assert.equal(delta.status, 'DERIVED_EXPECTATION_NOT_NATIVE_PROOF');
  assert.deepEqual(delta.reviewSha256,Object.fromEntries(input.packages.map(p=>[p.packagePath,p.reviewSha256])));
  assert.deepEqual(delta.sourceSha256,Object.fromEntries(input.ORDER.map(p=>[p,input.sources[p].sha256])));
  assert.equal(delta.qualifiedApplicationSha256, SQL_SHA);
  assert.equal(delta.qualifiedProvenanceSha256, PROVENANCE_SHA);
  assert.deepEqual(delta.counts, { beforeRoutines:812,afterRoutines:850,relations:170,tables:160,newFunctions:38,changedFunctions:55 });
  const changed=new Set(input.changedRoutines.map(s=>s.split('(')[0])),added=new Set(input.newRoutines.map(s=>s.split('(')[0]));
  assert.equal(changed.size,55);assert.equal(added.size,38);
  const seenChanged = new Set(), seenAdded = new Set(), seen = new Set();
  assert.equal(delta.functions.length, 93);
  for (const item of delta.functions) {
    assert.ok(!seen.has(item.identity), 'unique function delta'); seen.add(item.identity);
    assert.equal(identity('function_inventory', item.after), item.identity);
    assert.equal(identity('function_definitions', item.afterDefinition), item.identity);
    assert.equal(md5(item.afterDefinition.definition), item.after.pinned_definition_md5);
    assert.equal(item.after.owner, 'postgres');
    const name = item.after.schema + '.' + item.after.name;
    if (item.before === null) {
      assert.ok(added.has(name) && !seenAdded.has(name), 'only exact38 new routines'); seenAdded.add(name);
      assert.equal(item.beforeDefinition, null); assert.equal(item.beforeSha256, null);
      assert.equal(item.after.acl, '{postgres=X/postgres}', 'new helpers remain private');
    } else {
      assert.ok(changed.has(name) && !seenChanged.has(name), 'only exact55 changed routines'); seenChanged.add(name);
      assert.equal(identity('function_inventory', item.before), item.identity);
      assert.equal(digest(item.before), item.beforeSha256);
      assert.equal(md5(item.beforeDefinition.definition), item.before.pinned_definition_md5);
      assert.equal(item.before.acl, item.after.acl, 'existing routine ACL retained');
    }
  }
  assert.deepEqual(seenChanged, changed); assert.deepEqual(seenAdded, added);
  assert.deepEqual(delta.relations.map(x=>x.identity).sort(),[...Object.keys(COLUMNS),...NULLABLE].sort());
  for(const item of delta.relations){
    assert.equal(identity('application_relations',item.before),item.identity);
    assert.equal(identity('application_relations',item.after),item.identity);
    assert.equal(digest(item.before),item.beforeSha256);
    if(Object.hasOwn(COLUMNS,item.identity)){
      const prior=new Map(item.before.columns.map(c=>[c.name,c]));
      const addedColumns=item.after.columns.filter(c=>!prior.has(c.name));
      assert.deepEqual(addedColumns.map(c=>c.name),COLUMNS[item.identity]);
      assert.deepEqual(addedColumns.map(c=>[c.type,c.not_null,c.default_or_generated,c.identity,c.generated]),[['text',false,null,'',''],['uuid',false,null,'','']]);
      assert.deepEqual(addedColumns.map(c=>c.position),[Math.max(...item.before.columns.map(c=>c.position))+1,Math.max(...item.before.columns.map(c=>c.position))+2]);
      assert.deepEqual(item.after.columns.filter(c=>prior.has(c.name)),item.before.columns,'all original columns immutable');
      assert.equal(item.after.columns.length,item.before.columns.length+2);
    }else{
      assert.ok(NULLABLE.includes(item.identity));
      const old=item.before.columns.filter(c=>c.name==='price_rsd');assert.equal(old.length,1);assert.equal(old[0].not_null,true);
      assert.deepEqual(item.after.columns,item.before.columns.map(c=>c.name==='price_rsd'?{...c,not_null:false}:c),'only reviewed price nullability changes');
    }
    assert.deepEqual({...item.after,columns:item.before.columns},item.before,'all other relation metadata unchanged');
  }
  assert.deepEqual(Object.keys(delta.sections).sort(), [...SECTIONS].sort());
  for (const section of SECTIONS) {
    assert.deepEqual(delta.sections[section].map(c => c.identity).sort(), [...EXPECTED_SECTIONS[section]].sort(), 'exact ' + section + ' delta');
    for (const item of delta.sections[section]) {
      assert.ok(item.after, 'no declared metadata removal');
      assert.equal(identity(section, item.after), item.identity);
      assert.notEqual(item.after.kind, 'n', 'PG18-only not-null rows excluded');
      if (item.before) {
        assert.equal(identity(section, item.before), item.identity); assert.equal(digest(item.before), item.beforeSha256);
      } else assert.equal(item.beforeSha256, null);
    }
  }
  return delta;
}

function replaceRows(rows, section, changes) {
  const map = index(section, rows);
  for (const item of changes) {
    if (item.before === null) assert.equal(map.has(item.identity), false, 'new object must be absent: ' + item.identity);
    else assert.deepEqual(map.get(item.identity), item.before, 'exact preimage: ' + item.identity);
    map.set(item.identity, clone(item.after));
  }
  return sort(section, [...map.values()]);
}

function projectExpectedCapture(installed, delta, input) {
  validateDelta(delta, input);
  const provenance=input.frozen812.provenance;
  const out = clone(installed), catalog = out.catalog_sections;
  assert.deepEqual(out.function_inventory, catalog.function_inventory, 'capture aliases agree');
  assert.equal(catalog.application_relations.length, 170);
  const routines = catalog.function_inventory.filter(x => APP.has(x.schema));
  assert.equal(routines.length, 812);
  const pins = new Map(provenance.sections.function_inventory.objects.map(r => [r.identity, r.sha256]));
  assert.equal(pins.size, 812);
  const definitions = index('function_definitions', out.function_definitions);
  for (const row of routines) {
    const key = identity('function_inventory', row);
    assert.equal(digest(row), pins.get(key), 'all812 metadata preimage: ' + key);
    assert.equal(md5(definitions.get(key).definition), row.pinned_definition_md5, 'all812 definition preimage: ' + key);
  }
  for (const item of delta.functions) {
    if (item.before === null) assert.equal(definitions.has(item.identity), false);
    else assert.deepEqual(definitions.get(item.identity), item.beforeDefinition, 'full changed definition preimage');
    definitions.set(item.identity, clone(item.afterDefinition));
  }
  catalog.function_inventory = replaceRows(catalog.function_inventory, 'function_inventory', delta.functions);
  out.function_inventory = clone(catalog.function_inventory);
  out.function_definitions = sort('function_definitions', [...definitions.values()]);
  catalog.application_relations = replaceRows(catalog.application_relations, 'application_relations', delta.relations);
  for (const section of SECTIONS) catalog[section] = replaceRows(catalog[section], section, delta.sections[section]);
  assert.equal(catalog.function_inventory.filter(x => APP.has(x.schema)).length, 850);
  assert.equal(catalog.application_relations.length, 170);
  return out;
}

module.exports = { canonical, digest, identity, validateDelta, projectExpectedCapture, SECTIONS, EXPECTED_SECTIONS };
