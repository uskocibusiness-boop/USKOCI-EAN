'use strict';
// Dopuna 5 t. 1: Gemini receives a failed technical result and writes the final reply before the person sees it;
// only on failure, reply text only, own idempotent budget operation, and a safe fallback on any problem.
const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), ts = require('typescript');
const ROOT = path.resolve(__dirname, '..');
function loader(globals) {
  const modules = new Map();
  const load = name => {
    if (modules.has(name)) return modules.get(name).exports;
    const filename = path.join(ROOT, name);
    const js = ts.transpileModule(fs.readFileSync(filename, 'utf8'), { fileName: filename.replace(/\.mjs$/, '.ts'),
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText;
    const mod = { exports: {} }; modules.set(name, mod);
    new Function('require', 'module', 'exports', ...Object.keys(globals), js)(
      target => load(path.relative(ROOT, path.resolve(path.dirname(filename), target)).replaceAll(path.sep, '/')), mod, mod.exports, ...Object.values(globals));
    return mod.exports;
  };
  return load;
}
const RESERVATION = '11111111-2222-4333-8444-555555555555';
const receipt = body => ({ ok: true, body: { getReader: () => { let done = false; return {
  read: async () => done ? { done: true } : (done = true, { done: false, value: new TextEncoder().encode(JSON.stringify(body)) }), cancel() {} }; } } });
function setup({ budget = { admitted: true, reservationId: RESERVATION, replay: false, code: 'AI_TEST_RESERVED' }, reply, claimsSuccessfulSave = false, status = 200,
  finishReason = 'STOP', blockReason = null, blocked = false,
  result = { operation: 'WORKER_AREA', code: 'WORKER_AREA_UNRESOLVED', place: 'Petrovac na Mlavi' } } = {}) {
  const reservations = [], provider = [], usage = [];
  const load = loader({ fetch: async (url, init) => { reservations.push(JSON.parse(init.body)); return receipt(budget); } });
  const { technicalResultReply, technicalReplyOperationId } = load('supabase/functions/_shared/technicalResultReply.ts');
  const fetcher = async (url, init) => { provider.push({ url, body: JSON.parse(init.body) });
    return { ok: status === 200, json: async () => ({ usageMetadata: { promptTokenCount: 900, candidatesTokenCount: 40, totalTokenCount: 940 },
      ...(blockReason ? { promptFeedback: { blockReason } } : {}),
      candidates: [{ finishReason, safetyRatings: [{ blocked }], content: { parts: [{ text: JSON.stringify({ assistantMessage: reply, claimsSuccessfulSave }) }] } }] }) }; };
  const run = () => technicalResultReply({ apiKey: 'k', model: 'gemini-3.8-flash', supabaseUrl: 'https://x.invalid', serviceRoleKey: 'sb_secret_fixture',
    accountId: 'a', clientRequestId: 'c1', history: [{ role: 'ASSISTANT', body: 'Gde radite?' }, { role: 'USER', body: 'Radim u Petrovcu na Mlavi' }],
    userText: 'Radim u Petrovcu na Mlavi', result,
    fetcher, recordUsage: (op, u) => usage.push([op, u]) });
  return { run, reservations, provider, usage, technicalReplyOperationId };
}

test('technical reply rejects uncompleted or blocked JSON while retaining measured usage', async () => {
  for (const flags of [{ finishReason: 'MAX_TOKENS' }, { finishReason: 'SAFETY' }, { finishReason: null },
    { blockReason: 'SAFETY' }, { blocked: true }]) {
    const h = setup({ ...flags, reply: 'Područje nije promenjeno. U kojoj opštini radite?' });
    assert.equal(await h.run(), null);
    assert.equal(h.reservations.length, 1); assert.equal(h.provider.length, 1); assert.equal(h.usage.length, 1);
  }
});
test('Gemini writes the final reply from the structured result; usage is recorded on its own operation', async () => {
  const h = setup({ reply: 'Mesto „Petrovac na Mlavi“ nisam našao u Srbiji. Da li mislite na Petrovac ili na celu Braničevsku oblast?' });
  assert.match(await h.run(), /^Mesto „Petrovac na Mlavi“ nisam našao/);
  const op = await h.technicalReplyOperationId('c1', 'WORKER_AREA');
  assert.equal(h.reservations[0].p_operation_id, op); assert.notEqual(op, 'c1');
  assert.equal(await h.technicalReplyOperationId('c1', 'WORKER_AREA'), op, 'same request, same operation: a replay is refused, not paid twice');
  const system = h.provider[0].body.systemInstruction.parts[0].text;
  assert.match(system, /mesto „Petrovac na Mlavi“ nije pronađeno u Srbiji\. Područje rada NIJE promenjeno/);
  assert.match(system, /drugi nezavisni predlozi se proveravaju zasebno/);
  assert.match(system, /bez predlaganja drugog konkretnog mesta ili regije/);
  assert.doesNotMatch(system, /ostale jasne izmene profila jesu/);
  assert.equal(h.provider[0].body.contents.filter(c => c.role === 'user').length, 1, 'the current message is not repeated');
  assert.equal(h.provider[0].body.generationConfig.maxOutputTokens, 256);
  assert.deepEqual(h.provider[0].body.generationConfig.responseSchema.required, ['assistantMessage', 'claimsSuccessfulSave']);
  assert.deepEqual(h.usage, [[op, { promptTokens: 900, outputTokens: 40, totalTokens: 940 }]]);
});
test('a reply that claims saving, a budget refusal, a replay or a provider error keeps the server reply', async () => {
  assert.equal(await setup({ reply: 'Zabeležio sam Petrovac na Mlavi.', claimsSuccessfulSave: true }).run(), null);
  assert.equal(await setup({ reply: 'Nisam sačuvao Petrovac na Mlavi. Koje mesto ste mislili?' }).run(),
    'Nisam sačuvao Petrovac na Mlavi. Koje mesto ste mislili?');
  const refused = setup({ budget: { admitted: false, reservationId: null, replay: false, code: 'AI_TEST_BUDGET_EXHAUSTED' }, reply: 'x y' });
  assert.equal(await refused.run(), null); assert.equal(refused.provider.length, 0, 'no provider call without a reservation');
  const replay = setup({ budget: { admitted: false, reservationId: RESERVATION, replay: true, code: 'AI_TEST_OPERATION_REPLAY' }, reply: 'x y' });
  assert.equal(await replay.run(), null); assert.equal(replay.provider.length, 0);
  assert.equal(await setup({ reply: 'Koje mesto?', status: 500 }).run(), null);
});
test('the worker asks Gemini only for concrete unresolved or ambiguous areas, never for malformed output or an outage', () => {
  const src = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
  assert.match(src, /\['WORKER_AREA_UNRESOLVED','WORKER_AREA_AMBIGUOUS'\]\.includes\(areaFailure\.code\)/);
  assert.match(src, /assistantMessage:workerAreaFailureReply\(code,place\)/);
  assert.match(src, /if\(informed\) output=\{\.\.\.output,assistantMessage:informed\}/);
});

test('an ambiguous real place reaches Gemini as ambiguity, never as a nonexistent place', async () => {
  const h = setup({ reply: 'Postoji više mesta Kamenica. Koju opštinu mislite?',
    result: { operation: 'WORKER_AREA', code: 'WORKER_AREA_AMBIGUOUS', place: 'Kamenica' } });
  assert.match(await h.run(), /Koju opštinu/);
  const instruction = h.provider[0].body.systemInstruction.parts[0].text;
  assert.match(instruction, /više različitih mesta sa nazivom „Kamenica“/);
  assert.doesNotMatch(instruction, /nije pronađeno/);
});

test('MENI TREBA (Dopuna 8 t.4): a refused time, amount, task or place reaches Gemini as a result, never as a saved fact', async () => {
  const h = setup({ reply: 'Cenu u evrima ne mogu da upišem. Koliko je to u dinarima, ili da tražimo ponude?',
    result: { operation: 'NEED_TURN', code: 'PRICE_CURRENCY_UNSUPPORTED', detail: null } });
  assert.match(await h.run(), /u dinarima/);
  const system = h.provider[0].body.systemInstruction.parts[0].text;
  assert.match(system, /objavu zadatka \(MENI TREBA\)/);
  assert.match(system, /Cena NIJE upisana; ostali jasni podaci jesu/);
  assert.doesNotMatch(system, /radni profil/);
  assert.notEqual(await h.technicalReplyOperationId('c1', 'NEED_TURN'), await h.technicalReplyOperationId('c1', 'WORKER_AREA'));
  assert.equal(await setup({ reply: 'Sačuvao sam cenu.', claimsSuccessfulSave: true,
    result: { operation: 'NEED_TURN', code: 'PRICE_NOT_STATED' } }).run(), null);
});
test('MENI TREBA: rejected daily rate reaches Gemini as a fact-specific result for a natural question', async () => {
  const h = setup({ reply: 'Za pet dana po 1000 dinara to bi bilo 5000 dinara ukupno. Da li Vam taj iznos odgovara?',
    result: { operation: 'NEED_TURN', code: 'PRICE_BASIS_UNSUPPORTED' } });
  assert.match(await h.run(), /5000 dinara ukupno/);
  const instruction = h.provider[0].body.systemInstruction.parts[0].text;
  assert.match(instruction, /cena po danu.*NIJE upisana/);
  assert.match(instruction, /predložite ga kao pitanje za potvrdu/);
});
test('MENI TREBA: incomplete review asks for the one missing user fact through the existing Gemini reply path', async () => {
  const h = setup({ reply: 'Da li želite da navedete budžet ili da primate ponude?',
    result: { operation: 'NEED_TURN', code: 'REVIEW_INCOMPLETE', detail: 'da li imate okvirni budžet ili želite ponude' } });
  assert.match(await h.run(), /budžet ili da primate ponude/);
  const instruction = h.provider[0].body.systemInstruction.parts[0].text;
  assert.match(instruction, /Pregled NIJE spreman/);
  assert.match(instruction, /Pitajte samo za nedostajući korisnički podatak/);
  assert.doesNotMatch(instruction, /ne tvrdite da je to sačuvano/);
});
test('MENI TREBA: every server check that replaces the reply names its result; the reply is replaced only while unchanged', () => {
  const src = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
  for (const code of ['TASK_RELATION_DIFFERENT', 'TASK_RELATION_UNCLEAR', 'PRICE_CURRENCY_UNSUPPORTED', 'PRICE_NOT_STATED', 'PRICE_BASIS_UNSUPPORTED', 'REPEATED_SCHEDULE_UNSUPPORTED', 'PLACE_NOT_ACCEPTED'])
    assert.match(src, new RegExp(`'${code}'`), code);
  assert.match(src, /technicalResult: \{ code: 'SCHEDULE_CONFLICT'/);
  assert.match(src, /guardReply = aiTurn\.technicalResult \? aiTurn\.assistantMessage : null;/);
  const condition = src.match(/if \((aiTurn\.technicalResult && guardReply !== null && aiTurn\.assistantMessage === guardReply && aiTurn\.safety === 'CLARIFY'[\s\S]*?)\) \{/);
  assert.ok(condition, 'the actual Need check-reply branch is present');
  const shouldRequestCheckReply = new Function('aiTurn', 'guardReply', 'catalogCaptureIssue', `return Boolean(${condition[1]});`);
  const turn = { technicalResult: { code: 'PRICE_NOT_STATED' }, assistantMessage: 'Proverite cenu.', safety: 'CLARIFY', intentAllowsChanges: true };
  assert.equal(shouldRequestCheckReply(turn, turn.assistantMessage, null), true,
    'an ordinary rejected fact still receives Gemini wording from its technical result');
  assert.equal(shouldRequestCheckReply(turn, turn.assistantMessage, 'EXISTING_CATALOG_LABEL_REQUIRES_ID'), false,
    'the later catalog reply must not discard an earlier paid check reply');
  const intentCondition = src.match(/else if \((aiTurn\.intentDecision\?\.replyClaimed[\s\S]*?)\) \{/);
  assert.ok(intentCondition, 'the actual Need intent-reply branch is present');
  const shouldRequestIntentReply = new Function('aiTurn', 'catalogCaptureIssue', `return Boolean(${intentCondition[1]});`);
  const intentTurn = { ...turn, intentDecision: { replyClaimed: true, output: { assistantMessage: turn.assistantMessage } } };
  assert.equal(shouldRequestIntentReply(intentTurn, null), true,
    'an ordinary unperformed intent still receives its own Gemini wording');
  assert.equal(shouldRequestIntentReply(intentTurn, 'EXISTING_CATALOG_LABEL_REQUIRES_ID'), false,
    'the later catalog reply must not discard an earlier paid intent reply');
  assert.match(src, /if \(informed\) aiTurn = \{ \.\.\.aiTurn, assistantMessage: informed \};/);
  // Only the reply text changes: proposals, safety and dialogue stay what the server check decided.
  const block = src.slice(src.indexOf("measureAiPhase('NEED_CHECK_REPLY'"), src.indexOf("if (catalogCaptureIssue === 'EXISTING_CATALOG_LABEL_REQUIRES_ID'"));
  assert.doesNotMatch(block, /proposals:|safety:/);
});
test('typed catalog identity refusal reaches the existing budgeted Gemini reply path without inventing a user fact', async () => {
  for (const domain of ['NEED', 'WORKER']) {
    const h = setup({ reply: domain === 'NEED'
      ? 'Kategorija još nije potvrđena. Možete li mi reći više o poslu ako nešto nedostaje?'
      : 'Kategorija veštine još nije potvrđena. Opis profila možemo nastaviti.',
      result: { operation: 'CATALOG_CAPTURE', domain, code: 'EXISTING_CATALOG_LABEL_REQUIRES_ID' } });
    assert.match(await h.run(), /još nije potvrđena/);
    assert.equal(h.reservations[0].p_operation_id, await h.technicalReplyOperationId('c1', 'CATALOG_CAPTURE'));
    const instruction = h.provider[0].body.systemInstruction.parts[0].text;
    assert.match(instruction, /predlog nove kategorije ponavlja postojeći kanonski naziv/);
    assert.match(instruction, /Korisnik ne bira tehnički ID kategorije/);
    assert.match(instruction, /Druge nezavisno ispravne činjenice iz poruke mogu ostati u nacrtu/);
    assert.match(instruction, /ne tvrdite da je klasifikacija potvrđena/);
  }
  const rejected = setup({ reply: 'Klasifikacija je sačuvana.', claimsSuccessfulSave: true,
    result: { operation: 'CATALOG_CAPTURE', domain: 'NEED', code: 'EXISTING_CATALOG_LABEL_REQUIRES_ID' } });
  assert.equal(await rejected.run(), null);
  const need = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
  const worker = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
  assert.match(need, /const taxonomyPlan = singlePassCapturePlan\(builtTaxonomy, fullCatalog, \(code: string\)/);
  assert.match(worker, /const taxonomyPlan = singlePassCapturePlan\(builtTaxonomy, fullCatalog, \(code: string\)/);
  assert.match(need, /completionArgs = \{ \.\.\.identityArgs\(\), p_attempt_id: attemptId,[\s\S]*?p_proposals: needTurnPersistenceProposals\(aiTurn\)/);
  assert.match(worker, /completionOutput=\{\.\.\.completionOutput,safety:'CLARIFY',assistantMessage:informed\?\?/);
});
test('JA MOGU: catalog refusal does not discard an earlier paid intent reply', () => {
  const src = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
  const condition = src.match(/if\s*\((intentDecision\.replyClaimed[\s\S]*?)\) \{/);
  assert.ok(condition, 'the actual Worker intent-reply branch is present');
  const shouldRequestIntentReply = new Function('intentDecision', 'intentAllowsChanges', 'completionOutput', 'output',
    'catalogCaptureIssue', 'serviceChangesValid', `return Boolean(${condition[1]});`);
  const decision = { replyClaimed: true, output: { assistantMessage: 'Profil je sačuvan.' } };
  const turn = { assistantMessage: decision.output.assistantMessage, patch: { skills: ['Časovi jezika'] }, safety: 'ALLOW' };
  assert.equal(shouldRequestIntentReply(decision, true, turn, turn, null, true), true,
    'an ordinary unperformed edit still receives its own Gemini correction');
  assert.equal(shouldRequestIntentReply(decision, true, turn, turn, 'EXISTING_CATALOG_LABEL_REQUIRES_ID', true), false,
    'the catalog reply owns the final text when its identity refusal is known');
  assert.equal(shouldRequestIntentReply(decision, true, turn, turn, 'EXISTING_CATALOG_LABEL_REQUIRES_ID', false), true,
    'a rejected service edit has no catalog reply to replace the intent correction');
  assert.equal(shouldRequestIntentReply(decision, false, turn, turn, 'EXISTING_CATALOG_LABEL_REQUIRES_ID', true), true,
    'a read-only intent has no catalog reply to replace its correction');
});
test('JA MOGU: rejected mode is explained by Gemini from the structured result, without a lexical question classifier', async () => {
  const h = setup({ reply: 'Kako pružate časove francuskog: uživo, onlajn ili na oba načina?',
    result: { operation: 'WORKER_MODE', service: 'Časovi francuskog jezika' } });
  assert.match(await h.run(), /Kako pružate časove francuskog/);
  const op = await h.technicalReplyOperationId('c1', 'WORKER_MODE');
  assert.equal(h.reservations[0].p_operation_id, op);
  assert.match(h.provider[0].body.systemInstruction.parts[0].text, /predložena izmena za uslugu „Časovi francuskog jezika“ NIJE prihvaćena/);
  assert.doesNotMatch(h.provider[0].body.systemInstruction.parts[0].text, /vodi do ispravnog mesta/);
  const rejected = setup({ reply: 'Sačuvao sam način rada.', claimsSuccessfulSave: true,
    result: { operation: 'WORKER_MODE' } });
  assert.equal(await rejected.run(), null);
  const edge = fs.readFileSync(path.join(ROOT, 'supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
  assert.match(edge, /result:\{operation:'WORKER_MODE',service:invalidModeFailure\.service\}/);
  assert.doesNotMatch(edge, /workerModeRejectedReply/);
});
