const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

test('existing provider runtime gates preserve LAB production admission, DEV test fences and opt-outs', async () => {
  const { aiProviderRuntimeEnabled } = await import('../supabase/functions/_shared/taxonomyRuntimeConfig.mjs');
  const read = slug => fs.readFileSync(path.join(__dirname, '../supabase/functions', slug, 'index.ts'), 'utf8');
  const publication = read('uskoci-publication-evaluate');
  const qa = read('uskoci-qa-classify');
  const speech = read('uskoci-speech-session');
  const conditions = [
    ...Array.from(publication.matchAll(/if \((!providerKey[\s\S]*?)\) return (?:preResult\('SKIPPED'\)|notReady\()/g), m => m[1]),
    ...Array.from(qa.matchAll(/if \((Deno\.env\.get\('AI_PROVIDER'\)[\s\S]*?)\) return failure/g), m => m[1]),
    ...Array.from(speech.matchAll(/if \((!supabaseUrl[\s\S]*?)\) \{/g), m => m[1]),
  ];
  assert.equal(conditions.length, 4);
  // Only evaluate the exact trusted source's four admission expressions.
  const gates = conditions.map(c => new Function('Deno', 'aiProviderRuntimeEnabled',
    'providerKey', 'serviceKey', 'model', 'supabaseUrl', 'anonKey', 'serviceRoleKey',
    'return !(' + c.replace(/\(name:\s*string\)/g, '(name)') + ')'));
  const project = 'a0000000000000000001';
  const url = 'https://' + project + '.supabase.co';
  const base = { SUPABASE_URL: url, USKOCI_TAXONOMY_ALLOWED_PROJECT_REF: project,
    USKOCI_TAXONOMY_ROLLOUT_SCOPE: 'PROD', USKOCI_GEMINI_PRODUCTION_ENABLED: 'true',
    AI_PROVIDER: 'gemini', GEMINI_MODEL: 'gemini-3.8-flash',
    USKOCI_PUBLICATION_PRE_EVALUATION_ENABLED: 'true', USKOCI_QA_CLASSIFIER_ENABLED: 'true' };
  const cases = [
    ['production without test flags', {}, [1,1,1,1]],
    ['production disabled', {USKOCI_GEMINI_PRODUCTION_ENABLED:'false'}, [0,0,0,0]],
    ['wrong project', {USKOCI_TAXONOMY_ALLOWED_PROJECT_REF:'a0000000000000000002'}, [0,0,0,0]],
    ['wrong URL', {SUPABASE_URL:url+'/abc'}, [0,0,0,0]],
    ['DEV disabled', {USKOCI_TAXONOMY_ROLLOUT_SCOPE:'DEV'}, [0,0,0,0]],
    ['DEV paid only', {USKOCI_TAXONOMY_ROLLOUT_SCOPE:'DEV',USKOCI_GEMINI_PAID_TEST_ENABLED:'true'}, [1,1,1,0]],
    ['DEV speech allowed', {USKOCI_TAXONOMY_ROLLOUT_SCOPE:'DEV',USKOCI_GEMINI_PAID_TEST_ENABLED:'true',USKOCI_SPEECH_CONTROLLED_TEST_ENABLED:'true'}, [1,1,1,1]],
    ['QA disabled', {USKOCI_QA_CLASSIFIER_ENABLED:'false'}, [1,1,0,1]],
    ['pre-evaluation disabled', {USKOCI_PUBLICATION_PRE_EVALUATION_ENABLED:'false'}, [0,1,1,1]],
    ['no provider key', {}, [0,0,0,0], ''],
    ['no service key', {}, [0,0,1,0], 'x', ''],
    ['wrong model', {GEMINI_MODEL:'other'}, [0,0,0,1]],
  ];
  for (const [name, changes, expected, providerKey='x', serviceKey='s'] of cases) {
    const env = {...base, ...changes};
    const got = gates.map(gate => Number(gate({env:{get:key=>env[key]}}, aiProviderRuntimeEnabled,
      providerKey, serviceKey, env.GEMINI_MODEL, env.SUPABASE_URL, 'anon', serviceKey)));
    assert.deepEqual(got, expected, name);
  }
});
