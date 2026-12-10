'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');

const sourcePath = path.join(__dirname, '..', 'src', 'ui', 'location', 'LocationPointEditor.tsx');
const source = fs.readFileSync(sourcePath, 'utf8');

const parsed = ts.createSourceFile('LocationPointEditor.tsx', source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX);

// Extract the pure provider-result matching functions.
const statementsToKeep = [];
for (const stmt of parsed.statements) {
  if (ts.isTypeAliasDeclaration(stmt) && stmt.name.text === 'Props') break;
  if (ts.isImportDeclaration(stmt)) continue;
  statementsToKeep.push(stmt.getText(parsed));
}

const extractedSource = statementsToKeep.join('\n\n');
const compiled = ts.transpileModule(extractedSource, {
  compilerOptions: {
    target: ts.ScriptTarget.ES2022,
    module: ts.ModuleKind.CommonJS,
  },
}).outputText;

const context = {
  console,
  exports: {},
  module: { exports: {} },
  toSerbianLatin: (str) => {
    // Basic test fallback for toSerbianLatin if needed
    const cyr = 'абвгдђежзијклљмнњопрстћуфхцчџшАБВГДЂЕЖЗИЈКЛЉМНЊОПРСТЋУФХЦЧЏШ';
    const lat = ['a','b','v','g','d','đ','e','ž','z','i','j','k','l','lj','m','n','nj','o','p','r','s','t','ć','u','f','h','c','č','dž','š',
                 'A','B','V','G','D','Đ','E','Ž','Z','I','J','K','L','Lj','M','N','Nj','O','P','R','S','T','Ć','U','F','H','C','Č','Dž','Š'];
    let res = '';
    for (const ch of str) {
      const idx = cyr.indexOf(ch);
      res += idx >= 0 ? lat[idx] : ch;
    }
    return res;
  },
};

vm.runInNewContext(
  `
  ${compiled}
  this.candidateFitsSeed = candidateFitsSeed;
  this.searchTokens = searchTokens;
  `,
  context
);

test('the editor never substitutes a memorized place or a rewritten query for a provider search', () => {
  assert.doesNotMatch(source, /LOCAL_PLACE_FALLBACKS|resolveLocalPlaceFallback|SERBIAN_LOCATIVE_MAP|fallbackSearchQueries/);
  assert.match(source, /resolver\.search\(\{ text: searchText, countryCode, scopeKey \}\)/);
  assert.match(source, /const shownCameraHint = position \? undefined : cameraHint \?\? providerCameraHint/);
});

test('candidateFitsSeed: matches POI + city queries with or without comma', () => {
  const candidate = 'Pošta 11000 Beograd 6, Savska 2, Savski Venac, Beograd, Centralna Srbija, Srbija';

  assert.equal(context.candidateFitsSeed('pošta, beograd', candidate), true, 'comma query matches');
  assert.equal(context.candidateFitsSeed('pošta beograd', candidate), true, 'space query matches both tokens');
  assert.equal(context.candidateFitsSeed('pošta savska', candidate), true, 'street + POI matches');
});

test('candidateFitsSeed: keeps bare city as context-only (never an auto-pin)', () => {
  const candidate = 'Pošta 11000 Beograd 6, Savska 2, Savski Venac, Beograd, Centralna Srbija, Srbija';
  assert.equal(context.candidateFitsSeed('beograd', candidate), false, 'bare city without POI must not match a specific building');
  assert.equal(context.candidateFitsSeed('novi sad', candidate), false, 'other bare city fails');
});
