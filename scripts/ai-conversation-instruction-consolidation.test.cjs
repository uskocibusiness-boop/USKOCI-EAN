'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { interviewInstruction, interviewSchemaDescriptions } = require('../supabase/functions/_shared/interviewInstructions.mjs');
const { withSinglePassTaxonomySchemaV2 } = require('../supabase/functions/_shared/singlePassTaxonomy.mjs');
const { withConversationIntentSchema } = require('../supabase/functions/_shared/conversationIntent.mjs');
const { needProviderFactsSchema } = require('../supabase/functions/_shared/needProviderSchema.mjs');

test('ordinary turns use delta facts, preserve scope and defer generated metadata', () => {
  const need = interviewInstruction('NEED_SERVICE');
  assert.match(need, /više nezavisnih činjenica iz jedne poruke/);
  assert.match(need, /odmah vratite samo nove ili promenjene činjenice/);
  assert.match(need, /trajanje.*odmah dopunite u need.description/);
  assert.match(need, /taxonomyDecisions pripremite kada su osnovni uslovi za pregled poznati/);
  assert.match(need, /ne regenerišite naslov, opis ili klasifikaciju/);
  const worker = interviewInstruction('WORKER_CAPABILITY');
  assert.match(worker, /Sačuvane usluge i biografiju ne ponavljajte/);
  assert.match(worker, /Predlog u prirodnom odgovoru nije potvrđena usluga ili biografija/);
});

test('V2 active schema describes reusable identities and keeps technical decisions separate from prose', () => {
  const fields = withSinglePassTaxonomySchemaV2(withConversationIntentSchema({ properties:{
    safety:{}, assistantMessage:{}, dialogue:{properties:{taskRelation:{}, priceUnit:{},schedulePattern:{},scheduleLimits:{}}},
    facts:needProviderFactsSchema(['need.category','need.title','need.task_geography','need.handoff'], 12, true),
  }}));
  const before = structuredClone(fields);
  const schema = interviewSchemaDescriptions(fields,'NEED_SERVICE');
  assert.deepEqual(fields,before);
  const { taxonomyDecisions, facts, safety, conversationIntent } = schema.properties;
  assert.match(taxonomyDecisions.description, /new, changed or unresolved/);
  assert.match(taxonomyDecisions.description, /\[\] for a current reusable identity/);
  assert.match(taxonomyDecisions.description, /Price, time, place, headcount or rewording alone do not change competence/);
  assert.match(taxonomyDecisions.items.properties.service.description,/need not equal the task title or catalog label/);
  assert.match(safety.description,/REVIEW=safety review, never profile/);
  assert.match(conversationIntent.properties.kind.description,/No transfer.*never authorizes Save or publication/);
  assert.deepEqual(facts.items.required, ['key','value','evidence']);
  assert.equal(facts.items.properties.valueJson,undefined);
  assert.ok(schema.required.includes('claimsUnperformedAction'));
});
