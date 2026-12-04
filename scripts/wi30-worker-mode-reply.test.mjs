// WI-30 Worker: a rejected service-mode/handoff change must not erase Gemini's own useful question about the way of working.
// Only an unconfirmed claim is dropped; an unrelated question or no question keeps the honest status.
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { workerModeRejectedReply } from '../supabase/functions/_shared/workerServiceModeContext.mjs';

const STATUS = 'Promena načina rada ili predaje nije potvrđena. Ostali jasni podaci ostaju u nacrtu.';

describe('Worker mode rejection keeps one safe clarification', () => {
  it('keeps only the way-of-working question, without the preceding unconfirmed claim', () => {
    assert.equal(workerModeRejectedReply('Zabeležio sam da radite na daljinu. Da li časove držite uživo ili na daljinu?'),
      'Da li časove držite uživo ili na daljinu?');
    assert.equal(workerModeRejectedReply('Upisao sam dostavu. Kako klijent preuzima gotov rad?'), 'Kako klijent preuzima gotov rad?');
    assert.equal(workerModeRejectedReply('Da li dolazite kod klijenta?'), 'Da li dolazite kod klijenta?');
  });
  it('an unrelated question, a save claim or no question keeps the honest status', () => {
    assert.equal(workerModeRejectedReply('Zabeležio sam da radite na daljinu. Koju cenu nudite?'), STATUS);
    assert.equal(workerModeRejectedReply('Da li da sačuvam način rada na daljinu?'), STATUS);
    assert.equal(workerModeRejectedReply('Zabeležio sam da radite na daljinu.'), STATUS);
    assert.equal(workerModeRejectedReply(''), STATUS);
    assert.equal(workerModeRejectedReply(null), STATUS);
  });
  it('the Worker Edge uses it only for a rejected mode request; the prior bio is still withheld', () => {
    const edge = fs.readFileSync(new URL('../supabase/functions/uskoci-worker-interview/index.ts', import.meta.url), 'utf8');
    assert.match(edge, /assistantMessage:invalidModeRequest\s*\?\s*workerModeRejectedReply\(output\.assistantMessage\)/);
    assert.match(edge, /const \{bio: _unconfirmedModeBio, \.\.\.independent\}=output\.patch;/);
    assert.match(edge, /'Prethodni način rada, predaja i opis profila su zadržani\. Pregledajte nacrt pre čuvanja\.'/);
  });
});
