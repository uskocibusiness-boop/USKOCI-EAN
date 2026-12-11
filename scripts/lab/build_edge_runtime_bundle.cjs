#!/usr/bin/env node
'use strict';

// Build deploy inputs from a committed tree, including contracts imported from
// src/. No environment values or credentials are read. This is a LAB transfer
// tool, not an application readiness or paid-provider admission check.
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const ts = require('typescript');

const LAB_REF = 'fvyqqudqvizjrxaflhex';
const AUTH = Object.freeze({
  'uskoci-account-closure-worker': false,
  'uskoci-ai-interview': false,
  'uskoci-data-export-download': true,
  'uskoci-data-export-worker': false,
  'uskoci-location-search': true,
  'uskoci-media': true,
  'uskoci-publication-evaluate': true,
  'uskoci-push-transport': false,
  'uskoci-qa-classify': true,
  'uskoci-speech-session': true,
  'uskoci-worker-interview': false,
});
const sha256 = value => crypto.createHash('sha256').update(value).digest('hex');

function repositoryPath(value) {
  const normalized = path.posix.normalize(value);
  if (normalized.startsWith('../') || path.posix.isAbsolute(normalized)
      || normalized.includes('\\') || /[\0\r\n]/.test(normalized)
      || !/^(supabase\/functions\/|src\/)/.test(normalized))
    throw new Error('Dependency leaves the approved source tree: ' + value);
  return normalized;
}

function collectFiles(entrypoint, read, exists) {
  const collected = new Map();
  const external = new Set();
  function visit(raw) {
    const name = repositoryPath(raw);
    if (collected.has(name)) return;
    if (!exists(name)) throw new Error('Missing committed dependency: ' + name);
    const content = read(name);
    collected.set(name, content);
    const imports = ts.preProcessFile(content, true, true).importedFiles;
    for (const imported of imports) {
      const specifier = imported.fileName;
      if (specifier.startsWith('.')) {
        visit(path.posix.join(path.posix.dirname(name), specifier));
      } else {
        if (!/^(npm:|jsr:|https:\/\/)/.test(specifier))
          throw new Error('Unmapped external dependency: ' + specifier);
        external.add(specifier);
      }
    }
    // Deno discovers paired declarations for JS modules during validation.
    const declaration = name.endsWith('.mjs') ? name.slice(0, -4) + '.d.mts'
      : name.endsWith('.js') ? name.slice(0, -3) + '.d.ts' : null;
    if (declaration && exists(declaration)) visit(declaration);
  }
  visit(entrypoint);
  return {
    files: [...collected].sort(([a], [b]) => a.localeCompare(b))
      .map(([name, content]) => ({ name, content })),
    external: [...external].sort(),
  };
}

function buildBundles({ repository, sourceRef, projectRef = LAB_REF }) {
  if (projectRef !== LAB_REF) throw new Error('Only the owner-authorized LAB project is accepted');
  if (!/^[0-9a-f]{40}$/.test(sourceRef)) throw new Error('Use an exact committed SHA');
  const git = args => execFileSync('git', args, { cwd: repository, encoding: 'utf8', maxBuffer: 20 * 1024 * 1024 });
  const names = new Set(git(['ls-tree', '-r', '--name-only', sourceRef, '--', 'supabase/functions', 'src'])
    .trim().split('\n').filter(Boolean));
  const actual = [...names].filter(name => /^supabase\/functions\/[^/]+\/index\.ts$/.test(name))
    .map(name => name.split('/')[2]).sort();
  const expected = Object.keys(AUTH).sort();
  if (JSON.stringify(actual) !== JSON.stringify(expected))
    throw new Error('Review the active function inventory before transferring a changed set');
  const cache = new Map();
  const read = name => {
    if (!cache.has(name)) cache.set(name, git(['show', sourceRef + ':' + name]));
    return cache.get(name);
  };
  const bundles = actual.map(name => {
    const entrypoint_path = 'supabase/functions/' + name + '/index.ts';
    const dependency = collectFiles(entrypoint_path, read, file => names.has(file));
    // Include real Deno configuration files when the committed source owns one.
    // Relative import maps require explicit review, never an invented mapping.
    for (const config of ['supabase/functions/deno.json', 'supabase/functions/deno.jsonc',
      'supabase/functions/' + name + '/deno.json', 'supabase/functions/' + name + '/deno.jsonc']) {
      if (names.has(config) && !dependency.files.some(file => file.name === config))
        dependency.files.push({ name: config, content: read(config) });
    }
    dependency.files.sort((a, b) => a.name.localeCompare(b.name));
    return {
      project_id: projectRef, name, entrypoint_path, verify_jwt: AUTH[name], files: dependency.files,
      evidence: { sourceRef, external: dependency.external,
        files: dependency.files.map(file => ({ name: file.name,
          bytes: Buffer.byteLength(file.content), sha256: sha256(file.content) })),
        bundleSha256: sha256(JSON.stringify(dependency.files)),
      },
    };
  });
  return { projectRef, sourceRef, tree: git(['rev-parse', sourceRef + '^{tree}']).trim(), bundles };
}

if (require.main === module) {
  const [sourceRef, destination, selected] = process.argv.slice(2);
  if (!sourceRef || !destination) throw new Error('Usage: node scripts/lab/build_edge_runtime_bundle.cjs COMMIT OUTPUT_DIR [FUNCTION]');
  const repository = path.resolve(__dirname, '../..');
  const result = buildBundles({ repository, sourceRef });
  fs.mkdirSync(destination, { recursive: true });
  for (const bundle of result.bundles) {
    if (selected && bundle.name !== selected) continue;
    const { evidence, ...input } = bundle;
    fs.writeFileSync(path.join(destination, bundle.name + '.json'), JSON.stringify(input));
  }
  const manifest = { ...result, bundles: result.bundles.map(({ files, ...metadata }) => metadata) };
  fs.writeFileSync(path.join(destination, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
  console.log(JSON.stringify({ projectRef: result.projectRef, sourceRef, tree: result.tree,
    functions: result.bundles.map(bundle => ({ name: bundle.name, verify_jwt: bundle.verify_jwt,
      files: bundle.files.length, bytes: bundle.evidence.files.reduce((sum, file) => sum + file.bytes, 0),
      bundleSha256: bundle.evidence.bundleSha256 })) }));
}

module.exports = { LAB_REF, AUTH, repositoryPath, collectFiles, buildBundles };
