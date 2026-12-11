'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');

function loadReview() {
  const source = fs.readFileSync(path.join(process.cwd(), 'src/ui/legal/legalReview.ts'), 'utf8');
  const code = ts.transpileModule(source, { compilerOptions: {
    target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS,
  } }).outputText;
  const module = { exports: {} };
  new Function('module', 'exports', 'require', code)(module, module.exports, require);
  return module.exports;
}

test('a new legal version with unchanged bytes still requires its own acceptance', async () => {
  const { LegalReviewController, receiptMatchesDocuments } = loadReview();
  const hash = 'a'.repeat(64);
  const documents = version => [
    { kind: 'TERMS', version, sha256: hash, url: 'https://uskoci.rs/uslovi', publishedAt: '', effectiveAt: '' },
    { kind: 'PRIVACY', version, sha256: hash, url: 'https://uskoci.rs/privatnost', publishedAt: '', effectiveAt: '' },
  ];
  let version = 'v1';
  let calls = 0;
  const controller = new LegalReviewController({
    isOwner: () => true,
    newId: () => `request_${++calls}_legal_bundle`,
    readBundle: async () => ({ ok: true, podatak: { ready: true, acceptedCurrentBundle: false, reason: null, documents: documents(version) } }),
    readProcessors: async () => ({ ok: true, podatak: { ready: false } }),
    accept: async () => ({ ok: true, podatak: {
      accepted: true, idempotentReplay: false, acceptedAt: '',
      termsVersion: version, termsSha256: hash, privacyVersion: version, privacySha256: hash,
    } }),
    readAcceptance: async () => { throw new Error('No uncertain request'); },
  });
  try {
    controller.activate();
    await controller.refresh();
    await controller.accept(controller.snapshot().bundle);
    assert.equal(calls, 1);
    const receipt = controller.snapshot().receipt;
    assert.equal(receiptMatchesDocuments(receipt, documents('v1')), true);
    assert.equal(receiptMatchesDocuments(receipt, documents('v2')), false);
    version = 'v2';
    await controller.refresh();
    await controller.accept(controller.snapshot().bundle);
    assert.equal(calls, 2);
    assert.equal(controller.snapshot().receipt.termsVersion, 'v2');
  } finally { controller.deactivate(); }
});
