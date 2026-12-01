const test = require('node:test');
const assert = require('node:assert/strict');

test('Gemini usage telemetry emits only validated count fields', async () => {
  const { recordGeminiUsage } = await import('../supabase/functions/_shared/aiPhaseTiming.mjs');
  const original = console.info;
  let captured;
  console.info = (...args) => { captured = args; };
  try {
    recordGeminiUsage('NEED', 'gemini-3.8-flash', 'SSE', {
      usage: { promptTokens: 940, outputTokens: 170, totalTokens: 1110 },
      promptTokens: 900,
      candidateTokens: 120,
      thoughtTokens: 50,
      toolUsePromptTokens: 40,
      cachedPromptTokens: 300,
      userText: 'PRIVATE USER TEXT MUST NOT APPEAR',
      requestId: 'private-request-id',
      providerBody: 'PRIVATE PROVIDER BODY MUST NOT APPEAR',
    });
  } finally {
    console.info = original;
  }
  assert.equal(captured?.[0], 'AI_USAGE_TOKENS');
  const event = JSON.parse(captured[1]);
  assert.deepEqual(event, {
    version: 1,
    purpose: 'NEED',
    model: 'gemini-3.8-flash',
    source: 'SSE',
    promptTokens: 940,
    outputTokens: 170,
    totalTokens: 1110,
    providerPromptTokens: 900,
    candidateTokens: 120,
    thoughtTokens: 50,
    toolUsePromptTokens: 40,
    cachedPromptTokens: 300,
  });
  assert.equal(JSON.stringify(event).includes('PRIVATE'), false);
  assert.equal(JSON.stringify(event).includes('private-request-id'), false);
});

test('missing, malformed and untrusted usage values remain unknown', async () => {
  const { recordGeminiUsage } = await import('../supabase/functions/_shared/aiPhaseTiming.mjs');
  const original = console.info;
  let captured;
  console.info = (...args) => { captured = args; };
  try {
    recordGeminiUsage('OTHER', 'secret/key', 'UNKNOWN', {
      usage: null,
      promptTokens: null,
      candidateTokens: -1,
      thoughtTokens: '0',
      toolUsePromptTokens: undefined,
      cachedPromptTokens: 99,
      totalTokens: null,
    });
  } finally {
    console.info = original;
  }
  const event = JSON.parse(captured[1]);
  assert.equal(event.purpose, 'UNKNOWN');
  assert.equal(event.model, 'UNKNOWN');
  assert.equal(event.source, 'UNKNOWN');
  assert.equal(event.promptTokens, null);
  assert.equal(event.outputTokens, null);
  assert.equal(event.totalTokens, null);
  assert.equal(event.providerPromptTokens, null);
  assert.equal(event.candidateTokens, null);
  assert.equal(event.thoughtTokens, null);
  assert.equal(event.toolUsePromptTokens, null);
  assert.equal(event.cachedPromptTokens, 99);
});

test('telemetry logger failures never escape into the AI operation', async () => {
  const { recordGeminiUsage } = await import('../supabase/functions/_shared/aiPhaseTiming.mjs');
  const original = console.info;
  console.info = () => { throw new Error('log unavailable'); };
  try {
    assert.doesNotThrow(() => recordGeminiUsage('WORKER', 'gemini-3.8-flash', 'SSE', {}));
  } finally {
    console.info = original;
  }
});


test('first useful text telemetry records one duration and never logs provider text', async () => {
  const { createAiFirstTextRecorder } = await import('../supabase/functions/_shared/aiPhaseTiming.mjs');
  const originalNow = Date.now;
  const originalInfo = console.info;
  let now = 1000;
  const calls = [];
  try {
    Date.now = () => now;
    console.info = (...args) => calls.push(args);
    const record = createAiFirstTextRecorder('NEED', 900);
    record('');
    now = 1250;
    record('Prva korisna rečenica');
    now = 1600;
    record('Drugi fragment');
  } finally {
    Date.now = originalNow;
    console.info = originalInfo;
  }
  assert.deepEqual(calls, [['AI_FIRST_TEXT_MS', 'NEED', 350]]);
  assert.equal(JSON.stringify(calls).includes('Prva korisna rečenica'), false);
});

test('provider first text and first emitted stream text are separate count-only timings', async () => {
  const { createAiFirstTextRecorder } = await import('../supabase/functions/_shared/aiPhaseTiming.mjs');
  const originalNow = Date.now, originalInfo = console.info;
  let now = 1000;
  const calls = [];
  try {
    Date.now = () => now;
    console.info = (...args) => calls.push(args);
    const raw = createAiFirstTextRecorder('NEED', 900);
    const delivered = createAiFirstTextRecorder('NEED', 900, 'STREAM_DELIVERY');
    now = 1100; raw('PRIVATE TEXT');
    now = 1500; delivered('PRIVATE TEXT'); delivered('again'); raw('again');
  } finally {
    Date.now = originalNow;
    console.info = originalInfo;
  }
  assert.deepEqual(calls, [['AI_FIRST_TEXT_MS', 'NEED', 200], ['AI_FIRST_STREAM_DELIVERY_MS', 'NEED', 600]]);
  assert.equal(JSON.stringify(calls).includes('PRIVATE TEXT'), false);
});

test('both Edge interviews measure from request entry and count only emitted text deltas', () => {
  const fs = require('node:fs'), path = require('node:path');
  const need = fs.readFileSync(path.join(__dirname, '../supabase/functions/uskoci-ai-interview/index.ts'), 'utf8');
  const worker = fs.readFileSync(path.join(__dirname, '../supabase/functions/uskoci-worker-interview/index.ts'), 'utf8');
  assert.ok(need.includes("createAiFirstTextRecorder('NEED', requestStartedAt)"));
  assert.ok(need.includes("createAiFirstTextRecorder('NEED', requestStartedAt, 'STREAM_DELIVERY')"));
  assert.ok(need.includes("if (event.kind === 'text_delta') recordStreamDelivery(event.text);"));
  assert.ok(worker.includes("createAiFirstTextRecorder('WORKER',startedAt,'STREAM_DELIVERY')"));
  assert.ok(worker.includes("if(kind==='text_delta') recordStreamDelivery(extra.text);"));
});
