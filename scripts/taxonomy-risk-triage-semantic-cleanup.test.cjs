'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const candidate = fs.readFileSync(
  path.join(__dirname, 'sql/taxonomy_risk_triage_semantic_cleanup_20261210.candidate.sql'),
  'utf8',
);
const start = candidate.indexOf('CREATE OR REPLACE FUNCTION');
const end = candidate.indexOf('$function$;', start);
assert.ok(start >= 0 && end > start, 'complete function definition is present');
const definition = candidate.slice(start, end + '$function$;'.length);

test('previous deployed body reproduces the lexical veto', async () => {
  const previous = fs.readFileSync(
    path.join(__dirname, 'sql/risk_triage_semantic_list_20261209.sql'),
    'utf8',
  );
  const oldStart = previous.indexOf('CREATE OR REPLACE FUNCTION');
  const oldEnd = previous.indexOf('$function$;', oldStart);
  const db = new PGlite();
  try {
    await db.exec(`
      CREATE SCHEMA private;
      CREATE FUNCTION private.taxonomy_normalize_v1(t text)
      RETURNS text LANGUAGE sql IMMUTABLE
      AS 'select lower(translate(btrim(t),''ŠĐČĆŽšđčćž'',''SDCCZsdccz''))';
      CREATE TABLE private.work_taxonomy_risk_rules(
        pattern text, decision text, enabled boolean
      );
    `);
    await db.exec(previous.slice(oldStart, oldEnd + '$function$;'.length));
    const result = await db.query(
      'select private.taxonomy_risk_triage_v1($1) as decision',
      ['Popravljam sve vrste bicikala'],
    );
    assert.equal(result.rows[0].decision, 'NEEDS_CLARIFICATION');
  } finally {
    await db.close();
  }
});

test('technical and safety triage does not classify Serbian capability wording', async () => {
  const db = new PGlite();
  try {
    await db.exec(`
      CREATE SCHEMA private;
      CREATE FUNCTION private.taxonomy_normalize_v1(t text)
      RETURNS text LANGUAGE sql IMMUTABLE
      AS 'select lower(translate(btrim(t),''ŠĐČĆŽšđčćž'',''SDCCZsdccz''))';
      CREATE TABLE private.work_taxonomy_risk_rules(
        pattern text, decision text, enabled boolean
      );
      INSERT INTO private.work_taxonomy_risk_rules VALUES
        ('oruzj', 'BLOCKED', true),
        ('lekov', 'REVIEW_REQUIRED', true);
    `);
    await db.exec(definition);
    const check = async label => (await db.query(
      'select private.taxonomy_risk_triage_v1($1) as decision',
      [label],
    )).rows[0].decision;

    for (const label of [
      'Popravljam sve vrste bicikala',
      'Servis svih vrsta bicikala',
      'Sastavljanje nameštaja',
      'Ostalo',
    ]) {
      assert.equal(await check(label), 'LOW_RISK_CANDIDATE', label);
    }
    assert.equal(await check('Prodaja oružja'), 'BLOCKED');
    assert.equal(await check('Dostava lekova'), 'REVIEW_REQUIRED');
    assert.equal(await check('ab'), 'NEEDS_CLARIFICATION');
    assert.equal(await check('<x>'), 'NEEDS_CLARIFICATION');
  } finally {
    await db.close();
  }
});
