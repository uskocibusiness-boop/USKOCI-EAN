'use strict';
// Dopuna 9 t.17: a refused voice upload keeps its finite parser phase on the attempt; old Edge builds keep working.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const sql = fs.readFileSync(path.join(__dirname, 'sql/voice_failure_reason_20261210.sql'), 'utf8');
const edge = fs.readFileSync(path.join(__dirname, '../supabase/functions/uskoci-media/index.ts'), 'utf8');
const CODES = ['VOICE_SIZE_INVALID', 'VOICE_CONTAINER_INVALID', 'VOICE_FORMAT_UNSUPPORTED', 'VOICE_DURATION_INVALID', 'VOICE_PARSER_EXCEPTION'];

test('only the five finite phases, only on a FAILED attempt, set by FAIL from PROCESSING', () => {
  for (const c of CODES) assert.ok(sql.includes(`'${c}'`), c);
  assert.match(sql, /check \(failure_reason is null or \(state = 'FAILED' and failure_reason in \(/);
  assert.match(sql, /if a\.state = 'PROCESSING' then update private\.agreement_voice_uploads_v1 set state = 'FAILED', failure_reason = v->>'reason'/);
  assert.match(sql, /if p_operation = 'FAIL' and v <> '\{\}' and \(v - 'reason' <> '\{\}'/);
  assert.match(sql, /if p_operation in \('READ','CANCEL','DISPATCH'\) and v <> '\{\}'/);
});

test('the Edge sends the same finite phase it logs, never bytes or names', () => {
  assert.match(edge, /const reason=typeof parsed==='string'&&VOICE_REASONS\.includes\(parsed\)\?parsed:'VOICE_PARSER_EXCEPTION';/);
  assert.match(edge, /await call\('FAIL',\{reason\}\);/);
  const listed = edge.match(/const VOICE_REASONS=\[([^\]]+)\]/)[1].split(',').map(s => s.replace(/'/g, '').trim());
  for (const r of listed) assert.ok(CODES.includes(r), r);
});
