'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { interviewInstruction } = require('../supabase/functions/_shared/interviewInstructions.mjs');

for (const role of ['NEED_SERVICE','WORKER_CAPABILITY']) {
  test(role+' follows respectful Serbian and script without a question quota or closing phrase', () => {
    const prompt = interviewInstruction(role);
    assert.match(prompt, /prirodno i profesionalno na srpskom.*Vi\/Vam\/Vas.*pismo/);
    assert.match(prompt, /žargon/);
    assert.match(prompt, /diktir/);
    assert.doesNotMatch(prompt, /najviše jedno|jedno stvarno potrebno pitanje|2–3 detalja|DOMAĆIN|MAJSTOR|POMAGAČ/iu);
    assert.match(prompt, /Ne tražite dodatnu završnu poruku/);
    assert.match(prompt, /Objavu i Save izričito potvrđuje korisnik/);
  });
}
