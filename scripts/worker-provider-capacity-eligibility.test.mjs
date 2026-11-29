import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const sql=readFileSync(new URL('./sql/worker_provider_capacity_eligibility_candidate.sql',import.meta.url),'utf8');
const client=readFileSync(new URL('../src/data/applicationSelectionClientService.ts',import.meta.url),'utf8');
test('source candidate reuses all five DEV-preimage writers/readers',()=>{
 for(const hash of ["fd81bdd1a86946a43399e136d5534e99","2f9e140d4e938f6c7dda8829d41dd04a","b1a5edcba87bb880b998bca681344274","b427a00c3f10b651954e865fc3b62316","44ae50092bad09e66438afec2715c1db"])assert.ok(sql.includes(hash));
 assert.equal((sql.match(/EXECUTE replace\(d,/g)||[]).length,5);
 assert.doesNotMatch(sql,/CREATE\s+(TABLE|FUNCTION)/i);
});
test('source candidate guards unknown on shared fit, submission and stale resubmission',()=>{
 assert.match(sql,/provider_service_capacity_snapshot_v1\(p.account_id,n.category_id\)/);
 assert.equal((sql.match(/IF NOT coalesce\(v_capacity->>'capacity'/g)||[]).length,2);
 assert.match(client,/PROVIDER_CAPACITY_REQUIRED: 'Dopunite/);
});
test('source candidate reads the historical selected application version, never overwrites it',()=>{
 assert.match(sql,/v_price_snapshot.provider_capacity IN/);
 assert.match(sql,/v_price_snapshot.provider_capacity_category_id IS DISTINCT FROM v_need.category_id/);
 assert.match(client,/APPLICATION_PROVIDER_CAPACITY_REVIEW_REQUIRED: 'PT409'/);
 assert.doesNotMatch(sql,/UPDATE private.response_application_snapshots/i);
});
