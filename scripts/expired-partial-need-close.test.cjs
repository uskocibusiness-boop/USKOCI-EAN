'use strict';
// ROOT MASTER t. 50/66: a partially filled task past its window gets its remaining search closed by the system through the
// existing close mechanism and existing completion rule; nothing new, and the rollback restores the exact previous body.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const read=rel=>fs.readFileSync(path.join(__dirname,rel),'utf8');
const forward=read('sql/expired_partial_need_close_20261209.sql'),rollback=read('sql/rollback_expired_partial_need_close_20261209.sql');
const md5=(sql,tag)=>/IS DISTINCT FROM '([0-9a-f]{32})'/.exec(sql.slice(sql.indexOf(`DO $${tag}$`)))[1];
const body=forward.slice(forward.indexOf('CREATE OR REPLACE FUNCTION'),forward.indexOf('$function$;'));
test('only a past-window, partially selected, still-open task is closed, through the guarded close setting',()=>{
 const block=body.slice(body.indexOf("perform set_config('uskoci.need_lifecycle', 'CLOSE_REMAINING_SEARCH', true);"));
 assert.match(block,/where n\.status in \('PUBLISHED','SELECTION'\) and n\.remaining_search_closed_at is null/);
 assert.match(block,/and exists \(select 1 from public\.need_selections s where s\.need_id = n\.id and s\.status = 'SELECTED'\)/);
 assert.match(block,/n\.response_deadline is not null and n\.response_deadline <= p_at/);
 assert.match(block,/for update of n skip locked/,'a busy task is left for the next tick');
 assert.match(block,/update public\.needs set remaining_search_closed_at = p_at where id = any\(closed_needs\);/);
 assert.doesNotMatch(block,/remaining_search_closed_by_account_id|remaining_search_close_reason/,'a system close has no account and no reason');
 assert.doesNotMatch(block,/set status = 'COMPLETED'|set status = 'EXPIRED' where id/,'the task status is decided only by the existing completion rule');
 assert.match(block,/perform private\.sync_need_completion\(closed_need\);/);
 assert.match(block,/perform set_config\('uskoci\.need_lifecycle', 'EXPIRE', true\);/,'the expire setting is restored');
 assert.match(body,/'remainingSearchClosed', sc/);
});
test('the earlier expiry of unselected tasks is unchanged and the packages guard each other',()=>{
 const old=rollback.slice(rollback.indexOf('CREATE OR REPLACE FUNCTION'),rollback.indexOf('$function$;'));
 const head=s=>s.slice(0,s.indexOf("  ur := 0; -- Urgency is retired"));
 assert.equal(head(body).replace(/\n  closed_needs uuid\[\];\n  closed_need uuid;\n  sc integer := 0;/,''),head(old));
 assert.equal(md5(forward,'post'),md5(rollback,'pre'));assert.equal(md5(rollback,'post'),md5(forward,'pre'));
});
