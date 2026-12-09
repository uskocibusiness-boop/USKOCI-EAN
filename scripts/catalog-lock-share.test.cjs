'use strict';
// ROOT MASTER t. 37: catalog validation shares the control row; only catalog writers take it exclusively.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const read=rel=>fs.readFileSync(path.join(__dirname,rel),'utf8');
const forward=read('sql/catalog_lock_share_20261209.sql'),rollback=read('sql/rollback_catalog_lock_share_20261209.sql');
const md5=(sql,tag)=>/IS DISTINCT FROM '([0-9a-f]{32})'/.exec(sql.slice(sql.indexOf(`DO $${tag}$`)))[1];
test('validators share the catalog row; the rollback restores the exclusive lock',()=>{
 const body=forward.slice(forward.indexOf('CREATE OR REPLACE FUNCTION'),forward.indexOf('$function$;'));
 assert.match(body,/FROM private\.work_taxonomy_control WHERE singleton FOR SHARE;/);
 assert.doesNotMatch(body,/WHERE singleton FOR UPDATE/);
 assert.match(body,/IF v_version < p_version THEN/,'an older catalog than the bound one is still refused');
 assert.match(rollback,/WHERE singleton FOR UPDATE;/);
 assert.equal(md5(forward,'post'),md5(rollback,'pre'));assert.equal(md5(rollback,'post'),md5(forward,'pre'));
});
