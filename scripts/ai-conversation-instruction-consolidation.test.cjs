'use strict';
// Contract tests for what reaches the model. Conversation quality still
// requires real turns. Do not freeze particular sentences or question counts.
const test = require('node:test');
const assert = require('node:assert/strict');
const { interviewInstruction, interviewSchemaDescriptions } = require('../supabase/functions/_shared/interviewInstructions.mjs');
const { withSinglePassTaxonomySchemaV2 } = require('../supabase/functions/_shared/singlePassTaxonomy.mjs');
const { withConversationIntentSchema, workerServiceChangesSchema } = require('../supabase/functions/_shared/conversationIntent.mjs');
const { needProviderFactsSchema } = require('../supabase/functions/_shared/needProviderSchema.mjs');
const { workerProviderCapacitySchema, workerServiceModeSchema } = require('../supabase/functions/_shared/workerServiceModeContext.mjs');
const { workerAreaRequestSchema, resolveWorkerAreas } = require('../supabase/functions/_shared/workerAreaResolver.mjs');
const { WORKER_REGIONS } = require('../supabase/functions/_shared/workerRegions.mjs');

test('both roles share one advisor and product contract, without leaking instructions across interviews', () => {
  const need = interviewInstruction('NEED_SERVICE');
  const worker = interviewInstruction('WORKER_CAPABILITY');
  assert.throws(() => interviewInstruction('UNKNOWN'), /INTERVIEW_PURPOSE_INVALID/);
  const shared = need.split('MENI TREBA')[0];
  assert.equal(worker.split('JA MOGU')[0], shared);
  for (const token of ['USKOČI', 'Vi/Vam/Vas', 'pismo', 'diktir', 'predložite', 'Objavi zadatak', 'Uskoči i zaradi', 'Dogovor', 'pregled', 'dugmetom']) {
    assert.ok(shared.includes(token), token);
  }
  assert.doesNotMatch(shared, /najviše jedno|2–3 detalja|DOMAĆIN|MAJSTOR|POMAGAČ/iu);
  assert.doesNotMatch(need, /JA MOGU|biografij|pravno svojstvo/iu);
  assert.doesNotMatch(worker, /MENI TREBA|need\.|nedeljn[au] dostupnost/iu);
  assert.match(need, /need\.description.*trajanje/);
  assert.match(need, /privatnu adresu.*zasebno prikazane/);
  assert.match(worker, /Privatno lice.*trgovac/);
  assert.match(worker, /odbijanju predloga.*postojeću biografiju/);
});

function describedSchema(input, purpose) {
  const before = structuredClone(input);
  const schema = interviewSchemaDescriptions(input, purpose);
  assert.deepEqual(input, before);
  const shape = value => JSON.parse(JSON.stringify(value, (key, item) => key === 'description' ? undefined : item));
  assert.deepEqual(shape(schema), shape(input));
  const fields = schema.properties;
  assert.ok(schema.required.includes('claimsUnperformedAction'));
  const action = fields.taxonomyDecisions.items.properties.action;
  for (const choice of action.enum) assert.ok(action.description.includes(choice), choice);
  return fields;
}

test('NEED preserves typed financial evidence, task scope, mode and public/private location boundaries', () => {
  const fields = describedSchema(withSinglePassTaxonomySchemaV2(withConversationIntentSchema({ properties:{
    safety:{}, assistantMessage:{}, dialogue:{properties:{taskRelation:{}, priceUnit:{},schedulePattern:{},scheduleLimits:{}}},
    facts:needProviderFactsSchema(['need.category','need.title','need.description','need.price_mode','need.price_rsd',
      'need.price_basis','need.task_geography','need.handoff'], 12, true),
  }})), 'NEED_SERVICE');
  const { taxonomyDecisions, facts } = fields;
  assert.match(taxonomyDecisions.items.properties.service.description, /need\.category/);
  assert.deepEqual(facts.items.required, ['key','value','evidence']);
  const { key, value, evidence } = facts.items.properties;
  for (const token of ['RSD','TOTAL','HOURLY','PER_PERSON','OFFERS','private/contact']) assert.ok(key.description.includes(token), token);
  assert.match(evidence.description, /monetary/);
  const location = value.anyOf.find(v => v.properties?.mode);
  assert.match(location.properties.acceptsRemote.description, /STATIONARY.*AREA_BASED/);
  assert.doesNotMatch(JSON.stringify(fields), /RS-VO|providerCapacityChanges|biographyAction/);
});

test('WORKER uses the resolver’s real region codes, with no external lookup or guessed wider area', async () => {
  const base = withConversationIntentSchema({properties:{assistantMessage:{}, safety:{}, serviceChanges:workerServiceChangesSchema,
    patch:{properties:{displayName:{}, bio:{}, areaRequests:workerAreaRequestSchema}}}}, true);
  const fields = describedSchema(workerProviderCapacitySchema(workerServiceModeSchema(withSinglePassTaxonomySchemaV2(base))), 'WORKER_CAPABILITY');
  const { biographyAction, providerCapacityChanges, patch } = fields;
  assert.deepEqual(biographyAction.enum, ['UNCHANGED','SET','CLEAR']);
  assert.match(biographyAction.description, /UNCHANGED.*declined proposal/);
  const declaration = providerCapacityChanges.items.properties.capacity;
  for (const choice of declaration.enum) assert.ok(declaration.description.includes(choice), choice);
  const query = patch.properties.areaRequests.items.properties.query.description;
  const codes = JSON.parse(query.slice(query.indexOf('{')));
  assert.deepEqual(codes, WORKER_REGIONS);
  const areas = await resolveWorkerAreas(Object.keys(codes).map(query => ({kind:'REGION', countryCode:'RS', query, radiusKm:null})),
    {requestJson: () => assert.fail('Region choices are local')});
  assert.deepEqual(areas.map(a => [a.sourceRef, a.label]), Object.entries(codes).map(([code, label]) => ['region:'+code, label]));
});
