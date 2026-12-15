'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { interviewInstruction } = require('../supabase/functions/_shared/interviewInstructions.mjs');

test('the two active endpoints select only their own role and reject unknown domains', () => {
  for (const [slug,domain,other] of [['ai','NEED_SERVICE','WORKER_CAPABILITY'],['worker','WORKER_CAPABILITY','NEED_SERVICE']]) {
    const src = fs.readFileSync(path.join(__dirname, '../supabase/functions/uskoci-'+slug+'-interview/index.ts'),'utf8');
    assert.ok(src.includes("interviewInstruction('"+domain+"')"));
    assert.ok(!src.includes("interviewInstruction('"+other+"')"));
  }
  assert.throws(()=>interviewInstruction('UNKNOWN'),/INTERVIEW_PURPOSE_INVALID/);
  const need = interviewInstruction('NEED_SERVICE');
  const worker = interviewInstruction('WORKER_CAPABILITY');
  assert.match(need,/MENI TREBA priprema jedan konkretan zadatak/);
  assert.match(need,/stručnog izvršioca/);
  assert.doesNotMatch(need,/ponuda tek kada|biografija/);
  assert.match(worker,/istražite njegove veštine/);
  assert.match(worker,/izričito pravno svojstvo po usluzi/);
  assert.match(worker,/Predlog usluge postaje ponuda tek kada ga prihvati/);
  assert.doesNotMatch(worker,/need\.description|MENI TREBA/);
});
