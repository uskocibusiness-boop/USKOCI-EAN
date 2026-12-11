'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { collectFiles, buildBundles } = require('./lab/build_edge_runtime_bundle.cjs');

test('Edge bundle follows shared contracts across directories and includes paired types once', () => {
  const files = new Map([
    ['supabase/functions/test/index.ts', "import { a } from '../_shared/a.mjs'; import type { C } from '../../../src/contracts/c.ts';"],
    ['supabase/functions/_shared/a.mjs', "export { c as a } from '../../../src/contracts/c.ts';"],
    ['supabase/functions/_shared/a.d.mts', 'export declare const a: number;'],
    ['src/contracts/c.ts', 'export const c = 1; export type C = number;'],
  ]);
  const result = collectFiles('supabase/functions/test/index.ts', name => files.get(name), name => files.has(name));
  assert.deepEqual(result.files.map(file => file.name).sort(), [...files.keys()].sort());
  assert.deepEqual(result.external, []);
});

test('Edge bundle rejects missing and escaping dependencies before any deployment', () => {
  const root = 'supabase/functions/test/index.ts';
  assert.throws(() => collectFiles(root, () => "import '../missing.ts';", name => name === root), /Missing committed/);
  assert.throws(() => collectFiles(root, () => "import '../../../../outside.ts';", name => name === root), /approved source tree/);
  assert.throws(() => buildBundles({ repository: '.', sourceRef: 'a'.repeat(40), projectRef: 'leqcwgzvjsxugfgzdmth' }), /LAB project/);
  assert.throws(() => buildBundles({ repository: '.', sourceRef: 'HEAD' }), /exact committed SHA/);
});
