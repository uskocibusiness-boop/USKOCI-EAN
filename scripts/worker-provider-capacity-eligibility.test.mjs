import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const sql=readFileSync(new URL('./sql/worker_provider_capacity_eligibility_candidate.sql',import.meta.url),'utf8');
const client=readFileSync(new URL('../src/data/applicationSelectionClientService.ts',import.meta.url),'utf8');
test('source candidate leaves matching, ranking, Discovery and dispatch unchanged',()=>{
 for(const name of ['worker_need_fit_v1','worker_need_match_v1','match_detail_without_calendar','taxonomy_scope_eligible_v1','dispatch_cheap_candidate_admitted','rpc_discovery_v1']) assert.ok(!sql.includes(name),name);
 for(const hash of ['b1a5edcba87bb880b998bca681344274','b427a00c3f10b651954e865fc3b62316','44ae50092bad09e66438afec2715c1db'])assert.ok(sql.includes(hash));
 assert.equal((sql.match(/EXECUTE replace\(d,/g)||[]).length,3);
 assert.doesNotMatch(sql,/CREATE\s+(TABLE|FUNCTION)/i);
});
test('only application writers require a valid legal snapshot, either declaration equally',()=>{
 assert.equal((sql.match(/IF NOT coalesce\(v_capacity->>'capacity' IN \('PRIVATE','BUSINESS'\),false\)/g)||[]).length,2);
 assert.match(client,/PROVIDER_CAPACITY_REQUIRED: 'Dopunite/);
});
test('selection reads the historical application version, never rewrites it',()=>{
 assert.match(sql,/v_price_snapshot.provider_capacity IN \('PRIVATE','BUSINESS'\)/);
 assert.match(sql,/v_price_snapshot.provider_capacity_category_id IS DISTINCT FROM v_need.category_id/);
 assert.match(client,/APPLICATION_PROVIDER_CAPACITY_REVIEW_REQUIRED: 'PT409'/);
 assert.doesNotMatch(sql,/UPDATE private.response_application_snapshots/i);
});
