const test = require('node:test');
const assert = require('node:assert/strict');

const voiceModule = import('../supabase/functions/_shared/interviewVoiceInstruction.mjs');

test('shared interview voice keeps tone and script rules separate from business roles', async () => {
  const { interviewVoiceInstruction } = await voiceModule;
  const voice = interviewVoiceInstruction();
  assert.ok(voice.includes('USKOČI GLAS I TON'));
  assert.ok(voice.includes('PISMO-OGLEDALO'));
  assert.ok(voice.includes('RAZGOVORNI STIL'));
  assert.doesNotMatch(voice, /ULOGA NEED|ULOGA WORKER|DOMAĆIN|MAJSTOR|POMOĆNIK/u);
  assert.doesNotMatch(voice, /naručilac|uskočer/u);
});

test('shared voice requires respectful Serbian and follows the latest message script', async () => {
  const { interviewVoiceInstruction } = await voiceModule;
  const voice = interviewVoiceInstruction();
  assert.match(voice, /Vi\/Vam\/Vas/u);
  assert.match(voice, /ćirilicom/u);
  assert.match(voice, /latinicom/u);
  assert.match(voice, /Odgovorite na direktno pitanje/u);
});

test('ordinary replies are concise without a hard cap on direct questions or necessary clarification', async () => {
  const { interviewVoiceInstruction } = await voiceModule;
  const voice = interviewVoiceInstruction();
  assert.match(voice,/1–2 kratke rečenice za običnu poruku/u);
  assert.match(voice,/duže samo ako direktno pitanje ili važno razjašnjenje to zahteva/u);
  assert.match(voice,/Ne ponavljajte ceo poznati opis ili spisak/u);
});
