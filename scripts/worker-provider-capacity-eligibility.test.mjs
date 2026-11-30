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

test('stale resolution retains exact prior snapshot for the same category and never rewrites it',()=>{
 assert.match(sql,/s.response_version=v AND s.provider_capacity_category_id=c/);
 assert.match(sql,/private.stale_response_capacity_v1\(v_actor,v_response.id,v_response.current_version,v_need.category_id\)/);
 assert.match(sql,/expectedCapacityRevision/);
 assert.match(sql,/p_expected_capacity_revision IS DISTINCT FROM 0/);
});
test('application-only evidence cannot become a profile declaration implicitly',()=>{
 assert.match(sql,/d.declaration_scope='PROFILE'/);
 assert.match(sql,/gen_random_uuid\(\),'APPLICATION'/);
});

test('agreement terms bind the selected declaration and candidate lists remain visible',()=>{
 assert.match(sql,/PROVIDER_CAPACITY_AGREEMENT_TERMS_ANCHOR_DRIFT/);
 assert.match(sql,/'providerCapacity',jsonb_build_object\('capacity',v_price_snapshot.provider_capacity,/);
 assert.match(sql,/'revision',v_price_snapshot.provider_capacity_revision,'categoryId',v_price_snapshot.provider_capacity_category_id/);
 assert.match(sql,/CANDIDATE_CAPACITY_SELECTION_ANCHOR_DRIFT/);
 assert.match(sql,/c.provider_capacity_revision>0 and c.provider_capacity_category_id=v_need.category_id/);
});
