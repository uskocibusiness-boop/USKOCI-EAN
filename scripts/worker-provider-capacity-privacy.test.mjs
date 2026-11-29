import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const sql=read('./sql/worker_provider_capacity_privacy_candidate.sql');
test('owner-only export preserves existing datasets and includes only projected declaration fields',()=>{
 assert.match(sql,/data_export_worker_provider_capacities_v1\(t.provider_capacity_draft\)/);
 assert.match(sql,/data_export_worker_provider_capacities_v1\(t.envelope->'reviewedProviderCapacities'\)/);
 assert.match(sql,/OWN_ACCOUNT_V5_19/);
 assert.doesNotMatch(sql,/'evidence',/);
});
test('closure clears declaration draft with existing session erasure',()=>{
 assert.match(sql,/'provider_capacity_draft','\[\]'::jsonb/);
});
test('legacy routes open the same owned interview, never submit an application or declaration',()=>{
 assert.match(read('../src/app/(app)/profil/usluga-iz-prijave.tsx'),/<WorkerAiTopicEntry part="skills"/);
 assert.doesNotMatch(read('../src/app/(app)/profil/usluga-iz-prijave.tsx'),/applicationServiceClientService|\.save\(/);
 assert.doesNotMatch(read('../src/app/(app)/profil/podesavanja.tsx'),/providerCapacityPreviewBuilt/);
 assert.doesNotMatch(read('../src/ui/settings/AccountSettingsPresentation.tsx'),/row\('Svojstvo pružaoca usluge'/);
});
