'use strict';
// Dopuna 10 t.19 (owner): output room 4096 tokens everywhere the model answer is bounded; a cut answer is never parsed or saved.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const read = (f) => fs.readFileSync(path.join(__dirname, '..', f), 'utf8');

test('the shared limit, the prepared-input checks in Edge and SQL agree on 4096', () => {
  assert.match(read('supabase/functions/_shared/aiTestBudget.ts'), /llmMaxOutputTokens: 4096,/);
  assert.match(read('supabase/functions/_shared/preparedAiInput.ts'), /config\.maxOutputTokens !== 4096/);
  assert.match(read('scripts/sql/ai_output_4096_step2_20261210.sql'), /OR request#>'\{generationConfig,maxOutputTokens\}' IS DISTINCT FROM '4096'::jsonb/);
  assert.match(read('scripts/sql/ai_output_4096_step1_20261210.sql'), /NOT IN \('2048'::jsonb,'4096'::jsonb\)/);
});

test('an answer cut at the limit is refused on both NEED paths and in the stream', () => {
  assert.match(read('supabase/functions/uskoci-ai-interview/index.ts'), /if \(candidate\?\.finishReason && candidate\.finishReason !== 'STOP'\) throw new Error\('AI_OUTPUT_INCOMPLETE'\);/);
  assert.match(read('supabase/functions/_shared/geminiTaskStream.ts'), /if \(candidate\.finishReason && candidate\.finishReason !== 'STOP'\) throw new Error\('AI_STREAM_INCOMPLETE'\);/);
});
