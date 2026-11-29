import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const sql=readFileSync(new URL('./sql/worker_provider_capacity_eligibility_candidate.sql',import.meta.url),'utf8');
test('application and readback include the same optional declaration in their durable request digest',()=>{
 assert.equal((sql.match(/jsonb_build_object\('providerCapacityDeclaration',p_provider_capacity\)/g)||[]).length,2);
 assert.match(sql,/f7e9160f6467549680dfc7633315c41c/);
});
test('missing service declaration can be supplied without a profile or matching write',()=>{
 assert.match(sql,/APPLICATION_PROVIDER_DECLARATION_REQUIRED/);
 assert.match(sql,/INSERT INTO private.provider_capacity_declarations_v1/);
 assert.doesNotMatch(sql,/UPDATE public.app_profiles|INSERT INTO public.app_profiles|private.worker_need_fit_v1|private.match_detail_without_calendar/);
});
test('selection reads the historical selected application version',()=>{
 assert.match(sql,/v_price_snapshot.provider_capacity IN \('PRIVATE','BUSINESS'\)/);
 assert.doesNotMatch(sql,/UPDATE private.response_application_snapshots/i);
});
