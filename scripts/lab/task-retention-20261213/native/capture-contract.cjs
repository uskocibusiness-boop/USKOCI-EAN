'use strict';
// Kanonski PG17 oblik novih objekata, izveden van budućeg native izvršenja.
// Ovaj ulaz je pregledan SQL ugovor; PGlite nije dokaz native uspeha.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {fixture,read}=require('../fixture.cjs');
const sha=value=>crypto.createHash('sha256').update(value).digest('hex');
async function contract() {
 let close;const f=await fixture({after(fn){close=fn;}});
 try {
  await f.db.exec('set search_path=pg_catalog;');
  const capture=fs.readFileSync(path.resolve(__dirname,'../../../bootstrap/capture-metadata.sql'),'utf8');
  const head=capture.slice(capture.indexOf('WITH app_namespaces AS MATERIALIZED ('),capture.indexOf('), policy_rows AS MATERIALIZED ('))+')';
  const newNames=JSON.parse(read('manifest.json')).newFunctions;
  const functions=(await f.db.query(`${head} select f.*,pg_get_functiondef(to_regproc(f.schema||'.'||f.name)) definition from function_rows f where f.schema||'.'||f.name=any($1) order by schema,name,identity_arguments`,[newNames])).rows;
  for(const row of functions) delete row.effective_access;
  const relations=(await f.db.query(`${head} select * from relation_rows where (schema,name) in (('public','needs'),('private','retention_jobs'),('private','retention_scan_cursors')) order by schema,name`)).rows;
  const additions={needs:['retention_terminal_at'],retention_jobs:['need_id','execution_backend_pid','execution_transaction_id'],retention_scan_cursors:['terminal_at','need_id','last_dataset']};
  const columns=relations.map(row=>({schema:row.schema,relation:row.name,originalColumnCount:Math.min(...row.columns.filter(c=>additions[row.name].includes(c.name)).map(c=>c.position))-1,
   additions:row.columns.filter(c=>additions[row.name].includes(c.name))}));
  const constraintNames=['retention_jobs_dataset_check','retention_jobs_execution_check','retention_jobs_need_id_key','retention_scan_task_check','retention_scan_dataset_check'];
  const constraints=(await f.db.query(`${head} select * from constraint_rows where name=any($1) order by schema,relation,name`,[constraintNames])).rows;
  const indexes=(await f.db.query(`${head} select * from index_rows where name=any($1) order by schema,relation,name`,[['retention_jobs_need_id_key','needs_retention_terminal_idx','needs_retention_owner_terminal_idx']])).rows;
  if(functions.length!==5||constraints.length!==5||indexes.length!==3)throw Error('O10_KATALOG_OBUHVAT_PROMENJEN');
  return {schemaVersion:'O10_PREGLEDANI_KATALOSKI_UGOVOR_V1',scope:'PGLITE_CANONICALIZATION_NOT_NATIVE_EVIDENCE',
   schemaSha256:sha(read('schema.sql')),definitionsSha256:sha(read('definitions.sql')),functions,columns,constraints,indexes};
 } finally {await close();}
}
module.exports={contract};
if(require.main===module)contract().then(value=>{
 const output=JSON.stringify(value,null,2)+'\n';
 if(process.argv[2]==='--write')fs.writeFileSync(path.join(__dirname,'catalog-contract.json'),output);else process.stdout.write(output);
}).catch(error=>{console.error(error.message);process.exitCode=1;});
