/** Explicit operator command, never imported into the app. No network on dry
 * run. Uses only the LAB project and public OSM references returned by the
 * read-only backfill-needed.sql; never geocodes a name or a user's location. */
import fs from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { ensureWorkerCityBoundaries } from '../../../supabase/functions/_shared/workerLocalityBoundary.mjs';
import { supabaseServiceHeaders } from '../../../supabase/functions/_shared/supabaseKeys.mjs';

const allowed = new Set(['--input','--receipt','--apply']);
const args = process.argv.slice(2), options = {};
for (let i=0;i<args.length;i++) {
  if (!allowed.has(args[i])) throw Error('M01_BACKFILL_ARGUMENT_INVALID');
  if (args[i] === '--apply') options.apply = true;
  else {
    const key = args[i].slice(2), value = args[++i];
    if (!value || value.startsWith('--') || options[key]) throw Error('M01_BACKFILL_ARGUMENT_INVALID');
    options[key] = value;
  }
}
if (!options.input) throw Error('M01_BACKFILL_INPUT_REQUIRED');
const inputText = await fs.readFile(options.input,'utf8');
if (Buffer.byteLength(inputText)>2097152) throw Error('M01_BACKFILL_INPUT_TOO_LARGE');
const input = JSON.parse(inputText);
if (input?.schema !== 'USKOCI_M01_BACKFILL_V1' || input.targetProjectRef !== 'fvyqqudqvizjrxaflhex'
 || Object.keys(input).sort().join(',') !== 'schema,sourceRefs,targetProjectRef'
 || !Array.isArray(input.sourceRefs) || new Set(input.sourceRefs).size !== input.sourceRefs.length
 || input.sourceRefs.some(ref => typeof ref!=='string' || !/^osm:(node|way|relation):[1-9][0-9]{0,19}$/.test(ref)))
  throw Error('M01_BACKFILL_INPUT_INVALID');
const receipt = { schema:'USKOCI_M01_BACKFILL_RECEIPT_V1', targetProjectRef:input.targetProjectRef,
 inputSha256:createHash('sha256').update(inputText).digest('hex'), mode:options.apply?'APPLY':'DRY_RUN', references:[] };
if (!options.apply) {
  receipt.references = input.sourceRefs.map(sourceRef => ({sourceRef,state:'NOT_REQUESTED'}));
} else {
  const base = process.env.USKOCI_M01_LAB_URL, key = process.env.USKOCI_M01_LAB_SERVICE_KEY;
  const token = process.env.LOCATIONIQ_ACCESS_TOKEN;
  if (base !== 'https://fvyqqudqvizjrxaflhex.supabase.co' || !key || !token)
    throw Error('M01_BACKFILL_LAB_CONFIGURATION_REQUIRED');
  const controller = new AbortController();
  process.once('SIGINT',() => controller.abort());
  const requestJson = async (url,init,maximum,timeout,signal) => {
    const requestSignal = AbortSignal.any([signal,AbortSignal.timeout(timeout)]);
    const response = await fetch(url,{...init,redirect:'error',signal:requestSignal});
    if (!response.body || response.redirected) throw Error('M01_BACKFILL_RESPONSE_INVALID');
    const reader = response.body.getReader(), decoder = new TextDecoder('utf-8',{fatal:true});
    let bytes=0,body='';
    try {
      for (;;) { const part=await reader.read(); if(part.done)break; bytes+=part.value.byteLength;
        if(bytes>maximum)throw Error('M01_BACKFILL_RESPONSE_TOO_LARGE'); body+=decoder.decode(part.value,{stream:true}); }
      body+=decoder.decode();
      return {ok:response.ok,status:response.status,data:response.ok?JSON.parse(body):null};
    } finally { await reader.cancel().catch(()=>undefined); }
  };
  const rpc = async (name,args,timeout) => {
    const response=await requestJson(base+'/rest/v1/rpc/'+name,{method:'POST',headers:supabaseServiceHeaders(key,{
      'Content-Type':'application/json'}),body:JSON.stringify(args)},262144,timeout,controller.signal);
    if(!response.ok)throw Error('M01_BACKFILL_RPC_UNAVAILABLE');return response.data;
  };
  for (const sourceRef of input.sourceRefs) {
    try {
      await ensureWorkerCityBoundaries([{kind:'CITY',sourceRef,city:null}],{token,requestJson,signal:controller.signal,
        deadlineAt:Date.now()+12000,
        readReferences:(refs,timeout)=>rpc('rpc_read_locality_boundaries_service',{p_source_refs:refs},timeout),
        storeReference:(reference,timeout)=>rpc('rpc_store_locality_boundary_service',{p_source_ref:reference.sourceRef,
          p_country_code:reference.countryCode,p_locality_type:reference.localityType,p_geometry:reference.geometry},timeout)});
      receipt.references.push({sourceRef,state:'READY'});
    } catch(error) {
      const state=error instanceof Error && error.message==='WORKER_AREA_BOUNDARY_UNRESOLVED' ? 'OWNER_AREA_CLARIFICATION_REQUIRED'
        : controller.signal.aborted ? 'CANCELLED' : 'LOOKUP_OR_STORAGE_UNAVAILABLE';
      receipt.references.push({sourceRef,state});
      if(controller.signal.aborted)break;
    }
  }
}
if(options.receipt)await fs.writeFile(options.receipt,JSON.stringify(receipt,null,2)+'\n',{mode:0o600});
process.stdout.write(JSON.stringify({mode:receipt.mode,total:input.sourceRefs.length,
 ready:receipt.references.filter(r=>r.state==='READY').length,
 unresolved:receipt.references.filter(r=>!['READY','NOT_REQUESTED'].includes(r.state)).length,
 receiptWritten:Boolean(options.receipt)})+'\n');
if(options.apply && receipt.references.some(r=>r.state!=='READY'))process.exitCode=1;
