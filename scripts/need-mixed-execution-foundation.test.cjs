'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const sql = readFileSync(join(__dirname, 'sql/need_mixed_execution_foundation_candidate.sql'), 'utf8');

test('mixed execution is explicit and leaves legacy and transport tasks unchanged', async () => {
  const db = new PGlite();
  try {
    await db.exec(`CREATE SCHEMA private; CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
      CREATE TABLE public.needs (id integer PRIMARY KEY, execution_location_mode text NOT NULL);
      INSERT INTO public.needs VALUES (1,'STATIONARY'),(2,'REMOTE'),(3,'POINT_TO_POINT'),(4,'AREA_BASED');`);
    await db.exec(sql);
    const before = await db.query(`SELECT id, accepts_remote,
      private.need_execution_scopes_v1(execution_location_mode, accepts_remote) AS scopes
      FROM public.needs ORDER BY id`);
    assert.deepEqual(before.rows.map(r => [r.id, r.accepts_remote, r.scopes]), [
      [1, false, ['ON_SITE']], [2, false, ['REMOTE']],
      [3, false, ['ON_SITE']], [4, false, ['ON_SITE']],
    ]);
    await db.exec('UPDATE public.needs SET accepts_remote = true WHERE id = 1');
    assert.deepEqual((await db.query(`SELECT private.need_execution_scopes_v1(execution_location_mode, accepts_remote) AS scopes FROM public.needs WHERE id=1`)).rows[0].scopes, ['ON_SITE','REMOTE']);
    await assert.rejects(db.exec('UPDATE public.needs SET accepts_remote = true WHERE id = 2'), /needs_accepts_remote_mode_chk/);
    await assert.rejects(db.exec('UPDATE public.needs SET accepts_remote = true WHERE id = 3'), /needs_accepts_remote_mode_chk/);
    await db.exec('UPDATE public.needs SET accepts_remote = true WHERE id = 4');
    assert.deepEqual((await db.query(`SELECT private.need_execution_scopes_v1(execution_location_mode, accepts_remote) AS scopes FROM public.needs WHERE id=4`)).rows[0].scopes, ['ON_SITE','REMOTE']);
  } finally {
    await db.close();
  }
});
