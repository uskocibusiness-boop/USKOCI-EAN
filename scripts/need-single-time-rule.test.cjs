'use strict';
// Dopuna 7 t. 2–7: one time rule for a task's search; no separate application deadline; expiry closes only the search.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const read=rel=>fs.readFileSync(path.join(__dirname,rel),'utf8');
const forward=read('sql/need_single_time_rule_20261209.sql'),rollback=read('sql/rollback_need_single_time_rule_20261209.sql');
const fn=(sql,name)=>{const i=sql.indexOf(`CREATE OR REPLACE FUNCTION ${name}(`);return sql.slice(i,sql.indexOf('$function$;',i));};
const md5s=(sql,tag)=>[...sql.slice(sql.indexOf(`DO $${tag}$`)).split(`END $${tag}$`)[0].matchAll(/IS DISTINCT FROM '([0-9a-f]{32})'/g)].map(m=>m[1]);
test('the search window is the task time only; a flexible task without an end stays open',()=>{
 const rule=fn(forward,'private.need_search_time_admitted_v1');
 assert.doesNotMatch(rule,/response_deadline/);
 assert.match(rule,/elsif n\.schedule_kind in \('FLEXIBLE','REMOTE_ANYTIME'\) then[\s\S]*return true;/);
 assert.match(rule,/if n\.schedule_kind='FIXED_WINDOW' then/);
});
test('expiry and search close use that one rule, keep Dogovori, include full tasks and tell the owner once',()=>{
 const el=fn(forward,'private.expire_lifecycle');
 assert.doesNotMatch(el,/response_deadline/);
 assert.equal((el.match(/not private\.need_search_time_admitted_v1\(/g)||[]).length,3);
 assert.match(el,/where n\.status in \('PUBLISHED','SELECTION','ACTIVE'\) and n\.remaining_search_closed_at is null/);
 assert.doesNotMatch(el,/update public\.agreements|update public\.need_selections/,'existing Dogovori are never changed by expiry');
 assert.match(el,/'NEED_SEARCH_ENDED', 'NEED', owner_need\.id/);
 assert.match(el,/'need-search-ended:' \|\| owner_need\.id::text/,'one notification per task (dedupe)');
 assert.match(el,/public\.fn_need_covered_slots\(closed_need\) < owner_need\.required_slots/,'no notice for a full task');
 assert.match(fn(forward,'private.category_of_event'),/'NEED_SEARCH_ENDED'/);
 assert.match(forward,/'CLARIFICATION_ANSWERED'::text, 'NEED_SEARCH_ENDED'::text\]/);
});
test('rollback restores the bodies and keeps delivered notifications (NOT VALID); guards cross-match',()=>{
 assert.match(rollback,/ADD CONSTRAINT user_activity_events_event_type_check [\s\S]*NOT VALID;/);
 assert.deepEqual(md5s(forward,'post'),md5s(rollback,'pre'));
 assert.deepEqual(md5s(rollback,'post'),md5s(forward,'pre'));
});
