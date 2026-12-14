'use strict';
// Offline comparison ONLY. No provider calls, live configuration or writes.
// The full stable V2 instruction is reused; only catalog data and its legend differ.
// Run from a checkout: node scripts/lab/gemini-live-20261214/catalog-encoding.cjs <snapshot.json> [absolute-private-output-directory]
// snapshot.json is the exact envelope returned by private.taxonomy_catalog_snapshot_v2().
const fs = require('node:fs'), path = require('node:path'), assert = require('node:assert/strict');
function buildCatalogVariants(rows) {
  const kindTags = { ROOT: 'R', GROUP: 'G', SERVICE: 'S' };
  const kindNames = { R: 'ROOT', G: 'GROUP', S: 'SERVICE' };
  const modeTags = { ON_SITE: 'O', REMOTE: 'R' };
  const modeNames = { O: 'ON_SITE', R: 'REMOTE' };
  const index = new Map(rows.map((row, i) => [row[0], i]));
  if (index.size !== rows.length) throw new Error('DUPLICATE_CATALOG_ID');
  const parentIndex = rows.map(([id, parent, kind, label, modes]) => {
    if (parent !== null && !index.has(parent)) throw new Error('MISSING_PARENT');
    if (!Object.hasOwn(kindTags, kind) || modes.some(mode => !Object.hasOwn(modeTags, mode)))
      throw new Error('UNKNOWN_KIND_OR_MODE');
    return [id, parent === null ? null : index.get(parent), kind, label, modes];
  });
  const compactTags = parentIndex.map(([id, parent, kind, label, modes]) =>
    [id, parent, kindTags[kind], label, modes.map(mode => modeTags[mode]).join('')]);
  const expandParent = ([id, parent, kind, label, modes]) =>
    [id, parent === null ? null : rows[parent][0], kind, label, modes];
  const restoredParent = parentIndex.map(expandParent);
  const restoredTags = compactTags.map(([id, parent, kind, label, modes]) =>
    expandParent([id, parent, kindNames[kind], label, [...modes].map(mode => modeNames[mode])]));
  const original = JSON.stringify(rows);
  if (JSON.stringify(restoredParent) !== original || JSON.stringify(restoredTags) !== original)
    throw new Error('CATALOG_ROUND_TRIP_FAILED');
  return { UUID: rows, PARENT_INDEX: parentIndex, PARENT_INDEX_TAGS: compactTags };
}

const legends = {
  "UUID": "[id,parentId,kind,label,modes]",
  "PARENT_INDEX": "[id,parentIndex,kind,label,modes]. parentIndex is the zero-based row index of the parent (including forward references), null only for the root. Always return the actual UUID from the id field, never a row index",
  "PARENT_INDEX_TAGS": "[id,parentIndex,kindTag,label,modeTags]. parentIndex is the zero-based row index of the parent (including forward references), null only for the root. kindTag R=ROOT, G=GROUP, S=SERVICE. modeTags is a string: O=ON_SITE, R=REMOTE, OR=both, empty for non-services. Return full original UUIDs, action names and mode names as required by the unchanged output schema, never row indices or short tags"
};
async function main() {
  const [input, output] = process.argv.slice(2);
  assert(input, 'CATALOG_SNAPSHOT_FILE_REQUIRED');
  const envelope = JSON.parse(fs.readFileSync(input, 'utf8'));
  const { singlePassTaxonomyInstructionV2 } = await import('../../../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const metrics = { catalogVersion: envelope.snapshot.version, fingerprint: envelope.catalogFingerprint,
    nodes: envelope.snapshot.nodes.length, providerCalls: 0, countTokens: null, roles: {} };
  const root = path.resolve(__dirname, '../../..');
  if (output) {
    assert(path.isAbsolute(output), 'ABSOLUTE_OUTPUT_PATH_REQUIRED');
    const resolved = path.resolve(output);
    assert(resolved !== root && !resolved.startsWith(root + path.sep), 'OUTPUT_MUST_BE_OUTSIDE_REPO');
    fs.mkdirSync(resolved, {recursive:true, mode:0o700});
  }
  for (const purpose of ['NEED_SERVICE','WORKER_CAPABILITY']) {
    const baseline = singlePassTaxonomyInstructionV2(envelope, purpose);
    const split = baseline.lastIndexOf('\n');
    assert(split >= 0, 'MISSING_CATALOG_PAYLOAD');
    const prefix = baseline.slice(0, split);
    const rows = JSON.parse(baseline.slice(split + 1));
    const expected = envelope.snapshot.nodes.slice().sort((a,b) => a.id<b.id?-1:a.id>b.id?1:0)
      .map(n => [n.id,n.parentId,n.kind,n.label,[...n.modes].sort()]);
    assert.deepEqual(rows, expected, 'BASELINE_SNAPSHOT_MISMATCH');
    assert.equal(prefix.split(legends.UUID).length, 2, 'BASELINE_LEGEND_NOT_UNIQUE');
    const variants = buildCatalogVariants(rows);
    const role = metrics.roles[purpose] = {};
    for (const [name, catalog] of Object.entries(variants)) {
      const payload = JSON.stringify(catalog);
      const prompt = prefix.replace(legends.UUID, legends[name]) + '\n' + payload;
      if(name==='UUID') assert.equal(prompt, baseline, 'BASELINE_NOT_EXACT');
      role[name] = { catalogUtf8Bytes: Buffer.byteLength(payload), completeTaxonomyInstructionUtf8Bytes: Buffer.byteLength(prompt) };
      if (output) fs.writeFileSync(path.join(output, purpose + '-' + name + '.txt'), prompt, {mode:0o600});
    }
  }
  process.stdout.write(JSON.stringify(metrics,null,2)+'\n');
}
if (require.main === module) main().catch(error=>{console.error(error.message);process.exitCode=1;});
module.exports = {buildCatalogVariants};
