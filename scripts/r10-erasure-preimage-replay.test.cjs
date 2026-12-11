'use strict';

// Reconstruct the live R10 erasure and source inputs from read-only catalog
// metadata. This is a preimage proof, not a post-cutover certificate.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');
const structure = require('../supabase/schema/current/r10-digest-structure-preimage-20261211.json');
const routines = require('../supabase/schema/current/r10-digest-routine-preimage-20261211.json');

const schemaDir = path.resolve(__dirname, '../supabase/schema/current');
const manifest = require('../supabase/schema/current/manifest.json');
const body = name => fs.readFileSync(path.join(schemaDir,
  manifest.entries.find(row => row.name === name).file), 'utf8');
const digestBody = name => body(name).match(/AS \$function\$([\s\S]*?)\$function\$/i)?.[1];
const canonical = name => name.replace(/,\s+/g, ',')
  .replace(/\btimestamptz\b/g, 'timestamp with time zone');
const digest = async (db, value) => (await db.query(
  "select encode(sha256(convert_to($1::jsonb::text,'UTF8')),'hex') as digest",
  [JSON.stringify(value)],
)).rows[0].digest;
const signatures = segment => [...segment.matchAll(/'([^']+)'/g)].map(match => match[1]);
const candidateFiles = [
  'taxonomy_risk_triage_semantic_cleanup_20261210.candidate.sql',
  'worker_v2_review_activation_integrated_20261211.candidate.sql',
  'taxonomy_v1_triage_retirement_20261211.candidate.sql',
  'wi62_taxonomy_pending_retirement_20261210.candidate.sql',
  'r10_wi62_taxonomy_retirement_digest.fixture.sql',
];
const candidate = file => fs.readFileSync(path.resolve(__dirname, 'sql', file), 'utf8');
const md5 = value => crypto.createHash('md5').update(value).digest('hex');
const definitions = sql => [...sql.matchAll(
  /CREATE OR REPLACE (?:FUNCTION|PROCEDURE)\s+([a-z_]+\.[a-z_0-9]+)\(([^)]*)\)([\s\S]*?)AS\s+(\$[a-z_0-9]*\$)([\s\S]*?)\4\s*;?/gi,
)].map(match => ({
  name: match[1], arity: match[2].trim() ? match[2].split(',').length : 0,
  body: match[5], header: match[3],
}));
const arity = signature => {
  const args = signature.slice(signature.indexOf('(') + 1, -1);
  return args ? args.split(',').length : 0;
};
const currentRoutine = definition => {
  const matches = routines.routines.filter(row =>
    row.signature.startsWith(`${definition.name}(`) && arity(row.signature) === definition.arity);
  assert.equal(matches.length, 1, `${definition.name}/${definition.arity}`);
  return matches[0];
};
const options = header => ({
  language: header.match(/\bLANGUAGE\s+([a-z]+)/i)?.[1].toLowerCase() ?? null,
  definer: /\bSECURITY\s+DEFINER\b/i.test(header),
  strict: /\bSTRICT\b|\bRETURNS NULL ON NULL INPUT\b/i.test(header),
  volatility: /\bIMMUTABLE\b/i.test(header) ? 'i' :
    /\bSTABLE\b/i.test(header) ? 's' : 'v',
  searchPath: header.match(/\bSET\s+search_path\s+TO\s+([^\n]+)/i)?.[1]
    .replace(/['"\s]/g, '') ?? null,
});

function digestLists(source, erasure) {
  const extra = erasure.match(/with extra_required as \(select signature,to_regprocedure\(signature\) oid from unnest\(array\[([\s\S]*?)\]::text\[\]\) signature\)/i);
  const mainStart = erasure.indexOf("unnest('{");
  const mainEnd = erasure.indexOf("}'::text[]) x", mainStart);
  const taxonomyStart = erasure.indexOf('unnest(ARRAY[', mainEnd);
  const taxonomyEnd = erasure.indexOf(']::text[]) x', taxonomyStart);
  const sourceList = source.match(/from unnest\(array\[([\s\S]*?)\]\) signature/i);
  assert.ok(extra && mainStart >= 0 && mainEnd > mainStart &&
    taxonomyStart > mainEnd && taxonomyEnd > taxonomyStart && sourceList,
  'complete digest signature selectors');
  return { extra: signatures(extra[1]), main: erasure.slice(mainStart + 8, mainEnd + 1),
    taxonomy: signatures(erasure.slice(taxonomyStart + 13, taxonomyEnd)),
    source: signatures(sourceList[1]) };
}

test('routine metadata readback is immutable, complete and contemporaneous with the structural capture', () => {
  const file = path.join(schemaDir, 'r10-digest-routine-preimage-20261211.json');
  assert.equal(crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex'),
    '91f27685b3df2d5976d6a787b180b380c91f9eb815f9f1b45f671b113a174fb4');
  assert.equal(routines.kind, 'R10_DIGEST_ROUTINE_PREIMAGE_ONLY');
  assert.equal(routines.project, structure.project);
  assert.equal(routines.routines.length, 784);
  assert.equal(new Set(routines.routines.map(row => row.signature)).size, 784);
  assert.equal(routines.schemaDigest, structure.schemaDigest);
  assert.equal(routines.erasureDigest, structure.erasureDigest);
  assert.equal(routines.sourceDigest, structure.sourceDigest);
  assert.equal(routines.redactionTriggerFunctions.length, 65);
  assert.equal(routines.sourceOrderCapturedAt, '2026-12-11T03:44:04.503191+00:00');
});

test('snapshot function bodies yield the captured pg_proc prosrc hashes', () => {
  for (const entry of manifest.entries.filter(row => row.schema === 'public' || row.schema === 'private')) {
    const parsed = definitions(fs.readFileSync(path.join(schemaDir, entry.file), 'utf8'));
    assert.equal(parsed.length, 1, entry.file);
    const matches = routines.routines.filter(row => row.signature.startsWith(
      `${entry.schema}.${entry.name}(`));
    assert.ok(matches.some(row => row.source === md5(parsed[0].body)), entry.file);
  }
});

test('candidate function definitions resolve to unique captured preimages', () => {
  for (const file of candidateFiles) {
    const sql = candidate(file);
    for (const definition of definitions(sql)) {
      const preimage = currentRoutine(definition);
      const entry = manifest.entries.find(row => row.file.endsWith('.sql') &&
        row.schema === definition.name.split('.')[0] &&
        row.name === definition.name.split('.')[1] &&
        definitions(fs.readFileSync(path.join(schemaDir, row.file), 'utf8'))
          .some(original => md5(original.body) === preimage.source));
      assert.ok(preimage && entry, `${file}: ${definition.name}`);
      const original = definitions(fs.readFileSync(path.join(schemaDir, entry.file), 'utf8'))[0];
      assert.deepEqual(options(definition.header), options(original.header),
        `${file}: ${preimage.signature}`);
    }
  }
});

test('integrated R10 fixture removes exactly the six retired source and erasure selectors', () => {
  const current = digestLists(digestBody('closure_source_digest_v5'),
    digestBody('closure_erasure_program_digest_v5'));
  const fixture = fs.readFileSync(path.resolve(__dirname,
    'sql/r10_wi62_taxonomy_retirement_digest.fixture.sql'), 'utf8');
  const postSource = fixture.match(/CREATE OR REPLACE FUNCTION private\.closure_source_digest_v5\(\)[\s\S]*?AS \$function\$([\s\S]*?)\$function\$/i)?.[1];
  const postErasure = fixture.match(/CREATE OR REPLACE FUNCTION private\.closure_erasure_program_digest_v5\(\)[\s\S]*?AS \$function\$([\s\S]*?)\$function\$/i)?.[1];
  assert.ok(postSource && postErasure);
  const post = digestLists(postSource, postErasure);
  const removedSource = current.source.filter(signature => !post.source.includes(signature));
  const removedTaxonomy = current.taxonomy.filter(signature => !post.taxonomy.includes(signature));
  assert.equal(current.source.length, 147);
  assert.equal(post.source.length, 141);
  assert.deepEqual(new Set(removedSource), new Set([
    'public.rpc_taxonomy_approve_admission(uuid,text,text)',
    'public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)',
    'private.taxonomy_pending_saved_event_v1()',
    'public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)',
    'public.rpc_taxonomy_commit_admission_service(uuid)',
    'private.taxonomy_reconcile_pending_reviews_v1(integer)',
  ]));
  assert.deepEqual(new Set(removedTaxonomy), new Set(removedSource));
  assert.deepEqual(post.extra, current.extra);
  assert.equal(post.main, current.main);
});

test('current full erasure and source digests are reproduced from read-only preimages', async () => {
  const db = new PGlite();
  try {
    const source = digestBody('closure_source_digest_v5');
    const erasure = digestBody('closure_erasure_program_digest_v5');
    const list = digestLists(source, erasure);
    const main = (await db.query('select unnest($1::text[]) as signature', [list.main]))
      .rows.map(row => row.signature);
    const selected = new Set([...list.extra, ...main, ...list.taxonomy,
      ...routines.redactionTriggerFunctions].map(canonical));
    const catalog = new Map(routines.routines.map(row => [canonical(row.signature), row]));
    assert.deepEqual([...selected].filter(name => !catalog.has(name)), []);
    // The readback is already in PostgreSQL's ORDER BY regprocedure::text order.
    // JavaScript's code-point ordering differs from the database collation.
    const functions = routines.routines.filter(row => selected.has(canonical(row.signature)));
    const input = {
      functions,
      tables: structure.erasureTables,
      datasetCatalog: structure.datasetCatalog,
      rowPolicies: structure.rowPolicies,
      triggerState: structure.triggerState,
    };
    assert.equal(await digest(db, input), structure.erasureDigest);
    assert.equal(list.source.length, 147);
    assert.deepEqual(list.source.map(canonical).filter(name => !catalog.has(name)), []);
    assert.deepEqual(new Set(routines.sourceSignatureOrder), new Set(list.source));
    const orderedSources = routines.sourceSignatureOrder.map(signature =>
      `${signature}:${catalog.get(canonical(signature)).source}`).join('\n');
    const sourcePayload = [structure.schemaDigest, structure.erasureDigest,
      routines.agreementInvalidationSurface, routines.agreementVoiceSurface,
      orderedSources].join(':');
    assert.equal(crypto.createHash('sha256').update(sourcePayload).digest('hex'),
      structure.sourceDigest);
  } finally { await db.close(); }
});

test('integrated source-only package predicts full R10 digest postimage from pinned preimages', async () => {
  const db = new PGlite();
  try {
    const postFunctions = structuredClone(routines.routines);
    const bySignature = new Map(postFunctions.map(row => [row.signature, row]));
    const dropped = new Set();
    for (const file of candidateFiles) {
      const sql = candidate(file);
      for (const definition of definitions(sql)) {
        const signature = currentRoutine(definition).signature;
        bySignature.get(signature).source = md5(definition.body);
      }
      for (const match of sql.matchAll(/^\s*drop function\s+([a-z_]+\.[a-z_0-9]+\([^)]*\))/gim))
        dropped.add(canonical(match[1]));
    }
    assert.equal(dropped.size, 18);
    assert.deepEqual([...dropped].filter(signature => !bySignature.has(signature)), []);
    const remaining = postFunctions.filter(row => !dropped.has(row.signature));
    assert.equal(remaining.length, 766);
    const postStructure = structuredClone(structure);
    const removedTables = new Set(['private.work_taxonomy_pending_control_v1',
      'private.work_taxonomy_pending_reviews_v1']);
    const removedTriggers = new Set([
      'private.ai_task_review_commands|taxonomy_pending_need_save_v1',
      'private.worker_ai_saves|taxonomy_pending_worker_save_v1',
      'private.work_taxonomy_pending_reviews_v1|closure_f01_immutable',
      'private.work_taxonomy_pending_reviews_v1|closure_f01_owned',
    ]);
    const qualified = table => table.includes('.') ? table : `public.${table}`;
    postStructure.schemaTables = postStructure.schemaTables.filter(row =>
      !removedTables.has(qualified(row.table))).map(row => ({
      ...row, triggers: row.triggers?.filter(trigger =>
        !removedTriggers.has(`${qualified(row.table)}|${trigger[0]}`)) ?? null,
    }));
    postStructure.erasureTables = postStructure.erasureTables.filter(row =>
      !removedTables.has(qualified(row[0])));
    postStructure.rowPolicies = postStructure.rowPolicies.filter(row =>
      !removedTables.has(qualified(row.table)));
    postStructure.triggerState = postStructure.triggerState.filter(row =>
      !removedTriggers.has(`${qualified(row[0])}|${row[1]}`));
    postStructure.datasetCatalog = postStructure.datasetCatalog.map(row => ({
      ...row, relations: row.relations.filter(relation =>
        relation !== 'private.work_taxonomy_pending_reviews_v1'),
    }));
    const fixture = candidate('r10_wi62_taxonomy_retirement_digest.fixture.sql');
    const sourceBody = fixture.match(/CREATE OR REPLACE FUNCTION private\.closure_source_digest_v5\(\)[\s\S]*?AS \$function\$([\s\S]*?)\$function\$/i)[1];
    const erasureBody = fixture.match(/CREATE OR REPLACE FUNCTION private\.closure_erasure_program_digest_v5\(\)[\s\S]*?AS \$function\$([\s\S]*?)\$function\$/i)[1];
    const selectors = digestLists(sourceBody, erasureBody);
    const main = (await db.query('select unnest($1::text[]) as signature',
      [selectors.main])).rows.map(row => row.signature);
    const selected = new Set([...selectors.extra, ...main, ...selectors.taxonomy,
      ...routines.redactionTriggerFunctions.filter(signature => !dropped.has(signature))]
      .map(canonical));
    const postCatalog = new Map(remaining.map(row => [canonical(row.signature), row]));
    assert.deepEqual([...selected].filter(signature => !postCatalog.has(signature)), []);
    const postInput = {
      functions: remaining.filter(row => selected.has(canonical(row.signature))),
      tables: postStructure.erasureTables,
      datasetCatalog: postStructure.datasetCatalog,
      rowPolicies: postStructure.rowPolicies,
      triggerState: postStructure.triggerState,
    };
    const erasurePost = await digest(db, postInput);
    const schemaPost = await digest(db, postStructure.schemaTables);
    assert.equal(schemaPost, 'c5ac9018ef788904ae276755e264add4e7a19524da3d09a89a94dbb779c84c96');
    const postSourceOrder = routines.sourceSignatureOrder.filter(signature =>
      selectors.source.includes(signature));
    assert.equal(postSourceOrder.length, 141);
    const sourceDigest = erasureDigest => crypto.createHash('sha256').update([
      schemaPost, erasureDigest, routines.agreementInvalidationSurface,
      routines.agreementVoiceSurface,
      postSourceOrder.map(signature =>
        `${signature}:${postCatalog.get(canonical(signature)).source}`).join('\n'),
    ].join(':')).digest('hex');
    const sourcePost = sourceDigest(erasurePost);
    assert.equal(erasurePost, 'f7ed71de0bc665fbe6c779dbeddc0ea93e4d40fe5e2776e8eb13fe096d35e9eb');
    assert.equal(sourcePost, 'ddbbead09517353e2e7fff8d41577132eb872728e065f1345afd68008d07f753');
    // The approved AI05 Save change removed only the global-version equality
    // check. Reconstruct the prior body to prove why the previous exact R10
    // postimage is no longer current, while retaining both fingerprint gates.
    const save = definitions(candidate('worker_v2_review_activation_integrated_20261211.candidate.sql'))
      .find(row => row.name === 'public.rpc_save_worker_ai_review');
    const previousBody = save.body.replace(
      " OR r.envelope->>'accountId' IS DISTINCT FROM auth.uid()::text",
      " OR r.envelope->'classificationCatalogVersion' IS DISTINCT FROM\n" +
      '    (SELECT to_jsonb(catalog_version) FROM private.work_taxonomy_control WHERE singleton)\n' +
      " OR r.envelope->>'accountId' IS DISTINCT FROM auth.uid()::text",
    ).replace(' -- A global catalog version increase is not staleness by itself. The capture\n' +
      ' -- validator below checks the bound version and every referenced live ID,\n' +
      ' -- parent and mode under this same catalog lock.\n', '');
    assert.notEqual(previousBody, save.body);
    assert.equal(md5(previousBody), 'c63cd74a399593745ba667b8477ebba4');
    const saveInput = postCatalog.get(canonical(currentRoutine(save).signature));
    assert.ok(postInput.functions.includes(saveInput), 'Save remains in the erasure inventory');
    saveInput.source = md5(previousBody);
    const previousErasure = await digest(db, postInput);
    assert.equal(previousErasure, '029a4a3940a285192a01ae00ac6d3f5c807bdaabeff056126b42deafd6e8bc38');
    assert.equal(sourceDigest(previousErasure), '11de0c8e2bfb97003f94f87449be9dd1bea661d4f8be7a317770bcf1d7750e85');
    saveInput.source = md5(save.body);
    // Rehashing the immutable postinput checks deterministic model replay.
    assert.equal(await digest(db, postInput), erasurePost);
  } finally { await db.close(); }
});
