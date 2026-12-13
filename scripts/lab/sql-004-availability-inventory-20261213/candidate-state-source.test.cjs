const assert = require('node:assert/strict');
const { createHash } = require('node:crypto');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const test = require('node:test');

const image = {
  forward: ['04e85d03f810996ad66b6e926336c9a7', '0398289686f9e9e823d76e0f21cef0b2'],
  rollback: ['446dccffa05d408fa8d4235345f0952d', '33f3648030e8b5cd955a52bdcf6c4ccd'],
};

function definitions(name) {
  const sql = readFileSync(join(__dirname, `candidate-state-${name}.sql`), 'utf8');
  const matches = [];
  let cursor = 0;
  while (true) {
    const start = sql.indexOf('CREATE OR REPLACE FUNCTION private.need_candidate_states_v5(', cursor);
    if (start < 0) break;
    const marker = sql.indexOf('AS $function$', start);
    const bodyStart = marker + 'AS $function$'.length;
    const bodyEnd = sql.indexOf('$function$;', bodyStart);
    assert.ok(marker > start && bodyEnd > bodyStart);
    matches.push({ sql: sql.slice(start, bodyEnd + '$function$;'.length), body: sql.slice(bodyStart, bodyEnd) });
    cursor = bodyEnd + '$function$;'.length;
  }
  assert.equal(matches.length, 2);
  assert.match(sql, /^BEGIN;/);
  assert.match(sql, /COMMIT;\s*$/);
  assert.match(sql, /private\.retention_ai_source_ready\(\)/);
  return matches.map((match) => ({
    sql: match.sql,
    body: match.body,
    hash: createHash('md5').update(match.body).digest('hex'),
  }));
}

test('SQL-004 candidate-state full bodies match exact LAB postimages and rollback preimages', () => {
  for (const mode of ['forward', 'rollback']) {
    const functions = definitions(mode);
    assert.deepEqual(functions.map(({ hash }) => hash), image[mode]);
    for (const { sql } of functions) {
      assert.equal(sql.includes('c.team_capacity'), false);
      assert.equal(sql.includes('p.team_capacity'), mode === 'rollback');
    }
  }
});

test('SQL-004 candidate-state forward and rollback replay in isolated PostgreSQL', async () => {
  const { PGlite } = await import('@electric-sql/pglite');
  const db = new PGlite();
  try {
    await db.exec('CREATE SCHEMA private; CREATE TABLE public.needs (id uuid);');
    await db.exec(`CREATE FUNCTION private.closure_source_digest_v5() RETURNS text LANGUAGE sql AS $$SELECT '963f372a22bdfb18453f2f2511b2fa41c538b27ff57db9b447c3181c39b7ae67'::text$$;
      CREATE FUNCTION private.retention_ai_source_ready() RETURNS boolean LANGUAGE sql AS $$SELECT true$$;`);
    for (const { sql } of definitions('rollback')) await db.exec(sql);
    for (const mode of ['forward', 'rollback']) {
      await db.exec(readFileSync(join(__dirname, `candidate-state-${mode}.sql`), 'utf8'));
      const result = await db.query("SELECT md5(prosrc) AS hash FROM pg_proc WHERE pronamespace='private'::regnamespace AND proname='need_candidate_states_v5' ORDER BY oid::regprocedure::text");
      assert.deepEqual(result.rows.map((row) => row.hash).sort(), [...image[mode]].sort());
    }
  } finally {
    await db.close();
  }
});
