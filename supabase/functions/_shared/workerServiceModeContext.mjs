import { normalizedClassificationIdentity } from './classificationEngine.mjs';
import { decodeServiceHandoff } from './serviceHandoff.mjs';
import { WORKER_SERVICE_LIMIT, WORKER_SERVICE_MODE_LIMIT } from './workerRegions.mjs';
// About 1 KB per declared service×mode change, the ratio of the former 12-change/12 KB bound.
const MODE_CHANGES_BYTES = 1024 * WORKER_SERVICE_MODE_LIMIT;

const record = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const uuid = value => typeof value === 'string' && /^[a-f\d]{8}(-[a-f\d]{4}){3}-[a-f\d]{12}$/i.test(value);
const mode = value => value === 'REMOTE' || value === 'ON_SITE';
const label = value => typeof value === 'string' && value.trim().length >= 3 && value.length <= 120 && !/[<>\u0000-\u001f]/.test(value);
const exact = (value, keys) => record(value) && Object.keys(value).length === keys.length && keys.every(key => Object.hasOwn(value, key));

/** Owned SQL context only. Catalog execution modes describe a category, never a worker's choices. */
export function readWorkerServiceModeContext(context) {
  const data = context.serviceModeContext;
  if (!exact(data, ['schemaVersion', 'revision', 'savedServices', 'draftServices', 'unresolvedServices'])
      || data.schemaVersion !== 'WORKER_SERVICE_MODE_CONTEXT_V1'
      || !Number.isSafeInteger(data.revision) || data.revision !== context.revision
      || !Array.isArray(context.candidate?.skills)) throw new Error('WORKER_MODE_CONTEXT_INVALID');
  const offered = new Set(context.candidate.skills.map(normalizedClassificationIdentity));
  for (const entries of [data.savedServices, data.draftServices]) {
    if (!Array.isArray(entries) || entries.length > WORKER_SERVICE_MODE_LIMIT) throw new Error('WORKER_MODE_CONTEXT_INVALID');
    const seen = new Set();
    for (const entry of entries) {
      const key = normalizedClassificationIdentity(entry?.service);
      const identity = key + '|' + entry?.mode;
      const typedDraft = entries === data.draftServices && Object.hasOwn(entry??{}, 'proposal');
      const p = typedDraft ? entry.proposal : null;
      const existing = p && ['REUSE_EXISTING','EXTEND_MODE'].includes(p.action);
      const novel = p && ['CREATE_CHILD','CREATE_NEW_BRANCH'].includes(p.action);
      const typedValid = typedDraft && record(p) && p.schema==='CATALOG_PROPOSAL_V2'
        && Number.isSafeInteger(p.version) && p.version>0 && typeof p.catalogFingerprint==='string'
        && /^[a-f0-9]{64}$/.test(p.catalogFingerprint)
        && p.service===entry.service && p.mode===entry.mode
        && (existing ? uuid(p.categoryId) && p.categoryId===entry.categoryId
          : novel && entry.categoryId===null && uuid(p.parentId) && Array.isArray(p.path) && p.path.length>0 && p.path.length<=32)
        && exact(p,['schema','version','catalogFingerprint','service','mode','action',...(existing?['categoryId']:['parentId','path'])]);
      if (!exact(entry, ['service', 'mode', 'categoryId', ...(typedDraft?['proposal']:[]), ...(Object.hasOwn(entry??{}, 'handoff') ? ['handoff'] : [])]) || !label(entry.service) || !mode(entry.mode)
          || (Object.hasOwn(entry, 'handoff') && (entry.mode !== 'REMOTE' || !decodeServiceHandoff(entry.handoff)))
          || (typedDraft ? !typedValid : !uuid(entry.categoryId)) || !offered.has(key) || seen.has(identity)) throw new Error('WORKER_MODE_CONTEXT_INVALID');
      seen.add(identity);
    }
  }
  if (!Array.isArray(data.unresolvedServices) || data.unresolvedServices.length > 2 * WORKER_SERVICE_LIMIT
      || data.unresolvedServices.some(service => !label(service) || !offered.has(normalizedClassificationIdentity(service))))
    throw new Error('WORKER_MODE_CONTEXT_INVALID');
  return data;
}

export function workerServiceModeSchema(schema) {
  return { ...schema, properties: { ...schema.properties, serviceModeChanges: {
    type: 'ARRAY', maxItems: WORKER_SERVICE_MODE_LIMIT,
    description: 'Changed modes or handoff of offered services; [] preserves all existing choices.',
    items: { type: 'OBJECT', required: ['service', 'modes'], properties: {
      service: { type: 'STRING', description: 'Exact effective offered service label.' },
      modes: { type: 'ARRAY', minItems: 1, maxItems: 2, items: { type: 'STRING', enum: ['ON_SITE', 'REMOTE'] },
        description: 'Complete intended mode set for this service.' },
      handoff: { type: 'OBJECT', required: ['required'], properties: {
        required: { type: 'BOOLEAN', description: 'False for digital work; true for physical exchange.' },
        shippingCountries: { type: 'ARRAY', minItems: 1, maxItems: 32, items: { type: 'STRING' } },
        localExchange: { type: 'OBJECT', required: ['countryCode', 'city'], properties: {
          countryCode: { type: 'STRING' }, city: { type: 'STRING' },
        } },
      }, description: 'REMOTE only. Omission preserves owned handoff. Physical exchange needs a stated shipping or local option.' },
    } },
  } } };
}



/** Structural admission only. The signed review and Save authorize a mode change. */
export function inspectWorkerModeRequests(serviceModeChangesJson, offered) {
  let changes = [];
  // Parse once for both accepted requests and rejected declarations. An invalid
  // declaration must not disappear and look like an unrelated profile edit.
  if (serviceModeChangesJson !== undefined && !(typeof serviceModeChangesJson==='string' && serviceModeChangesJson.trim()==='')) {
    const wire = typeof serviceModeChangesJson === 'string' ? serviceModeChangesJson : JSON.stringify(serviceModeChangesJson);
    if (new TextEncoder().encode(wire).byteLength > MODE_CHANGES_BYTES)
      return { requests: new Map(), invalidServices: new Set(offered.keys()) };
    try {
      // Frozen pre-consolidation requests keep their original JSON-string
      // shape. Both wire forms feed this one structural admission path.
      const value = typeof serviceModeChangesJson === 'string' ? JSON.parse(serviceModeChangesJson) : serviceModeChangesJson;
      if (!Array.isArray(value) || value.length > WORKER_SERVICE_MODE_LIMIT)
        return { requests: new Map(), invalidServices: new Set(offered.keys()) };
      changes = value;
    } catch {
      return { requests: new Map(), invalidServices: new Set(offered.keys()) };
    }
  }
  const requests = new Map(), declared = new Set();
  for (const change of changes) {
    const key = normalizedClassificationIdentity(change?.service);
    if (!key || !offered.has(key)) continue;
    // Count BEFORE validating the row: a valid row plus a malformed duplicate
    // is still ambiguous. Keep the key poisoned for every later occurrence.
    if (declared.has(key)) { requests.delete(key); continue; }
    declared.add(key);
    if (!exact(change, ['service', 'modes', ...(Object.hasOwn(change??{}, 'handoff') ? ['handoff'] : [])]) || !label(change.service)
        || offered.get(key) !== change.service
        || !Array.isArray(change.modes) || change.modes.length < 1 || change.modes.length > 2
        || !change.modes.every(mode) || new Set(change.modes).size !== change.modes.length
        || (Object.hasOwn(change, 'handoff') && (!change.modes.includes('REMOTE') || !decodeServiceHandoff(change.handoff)))) continue;
    requests.set(key, change);
  }
  return { requests, invalidServices: new Set([...declared].filter(key => !requests.has(key))) };
}

// STAGED: per-service declaration contract for the existing worker interview.
// No live schema or prompt changes until SQL context, signed review and client
// are paired. These functions do not create a declaration or grant eligibility.
export function workerProviderCapacitySchema(schema) {
  return {...schema, properties:{...schema.properties, providerCapacityChanges:{
    type:'ARRAY', maxItems:WORKER_SERVICE_LIMIT,
    description:'Only explicit current-user declarations for effective offered services. [] preserves existing declarations.',
    items:{type:'OBJECT',required:['service','capacity','evidence'],properties:{
      service:{type:'STRING',description:'Exact effective offered service label.'},
      capacity:{type:'STRING',enum:['PRIVATE','BUSINESS']},
      evidence:{type:'STRING',description:'Verbatim current USER words in their original script; a short answer uses the scoped preceding question.'},
    }},
  }}, required:[...new Set([...(schema.required??[]),'providerCapacityChanges'])]};
}



export function inspectWorkerProviderCapacityChanges(raw, context, effectiveSkills, owned = []) {
  // Structural/provenance admission only, not a second semantic classifier.
  // Canonical category binding and stale revision checks belong to SQL.
  if(!Array.isArray(effectiveSkills)||!effectiveSkills.every(s=>typeof s==='string'&&s.trim()&&s.length<=120)
     ||new Set(effectiveSkills).size!==effectiveSkills.length||effectiveSkills.length>WORKER_SERVICE_LIMIT
     ||!Array.isArray(context?.messages)||!Array.isArray(owned))
    return {changes:[],invalidServices:[],valid:false};
  const offered=new Set(effectiveSkills);
  const invalidAll=()=>({changes:[],invalidServices:[...offered],valid:false});
  if((typeof raw!=='string'&&!Array.isArray(raw))||JSON.stringify(raw).length>2000*WORKER_SERVICE_LIMIT) return invalidAll();
  let rows;
  try { rows=typeof raw==='string'?JSON.parse(raw):raw; } catch { return invalidAll(); }
  if(!Array.isArray(rows)||rows.length>WORKER_SERVICE_LIMIT) return invalidAll();
  const current=context.messages.at(-1);
  if(current?.role!=='USER'||typeof current.body!=='string'||!current.body.trim())return invalidAll();
  const changes=new Map(), seen=new Set(), invalid=new Set();
  let malformed=false;
  for(const row of rows){
    if(!row||typeof row!=='object'||Array.isArray(row)||!offered.has(row.service)){malformed=true;continue;}
    const service=row.service;
    if(seen.has(service)){changes.delete(service);invalid.add(service);continue;}
    seen.add(service);
    if(Object.keys(row).length!==3||!Object.hasOwn(row,'capacity')||!Object.hasOwn(row,'evidence')
       ||!['PRIVATE','BUSINESS'].includes(row.capacity)||typeof row.evidence!=='string'
       ||!row.evidence.trim()||row.evidence.length>1000){invalid.add(service);continue;}
    const currentQuote=current.body.includes(row.evidence);
    // The normal path already has current evidence. Only a historical quote
    // needs to inspect earlier messages and the owned declaration.
    if(!currentQuote){
      const previous=context.messages.slice(0,-1).filter(m=>m?.role==='USER'&&typeof m.body==='string'&&m.body.includes(row.evidence));
      const prior=owned.filter(x=>x?.service===service&&['PRIVATE','BUSINESS'].includes(x.capacity));
      if(previous.length!==1||prior.some(x=>x.capacity!==row.capacity)){invalid.add(service);continue;}
    }
    changes.set(service,{service,capacity:row.capacity,evidence:row.evidence});
  }
  return {changes:[...changes.values()],invalidServices:[...invalid],valid:!malformed&&!invalid.size};
}

// The field is issued only by the paired server source. Old prepared turns
// continue with their frozen legacy shape; no independent client-side rollout.
export function readWorkerProviderCapacityContext(context) {
  const raw=context?.providerCapacityContext;
  if(!raw||raw.schemaVersion!=='WORKER_PROVIDER_CAPACITY_CONTEXT_V1'||raw.revision!==context.revision||
     !Array.isArray(raw.services)||raw.services.length>WORKER_SERVICE_LIMIT||!Array.isArray(context.candidate?.skills)||
     raw.services.length!==context.candidate.skills.length)return null;
  const seen=new Set();
  for(const row of raw.services){
    if(!row||typeof row.service!=='string'||!context.candidate.skills.includes(row.service)||seen.has(row.service)||
      !['PRIVATE','BUSINESS','UNKNOWN'].includes(row.capacity)||(row.categoryId!==null&&!uuid(row.categoryId))||
      !Number.isSafeInteger(row.previousRevision)||row.previousRevision<0||row.previousRevision>2147483647)return null;
    seen.add(row.service);
  }
  return raw;
}
/** Provider-only projection: keep service identity and declaration, not SQL revision
 * or transport envelope. The original owned context remains the binding authority. */
export function workerProviderCapacityPromptContext(owned) {
  return owned.services.map(({service, categoryId, capacity}) => ({service, categoryId, capacity}));
}

export function bindWorkerProviderCapacityProposals(raw, context, effectiveSkills, owned) {
  const result=inspectWorkerProviderCapacityChanges(raw,context,effectiveSkills,owned.services);
  // Only current USER evidence can create/change a declaration. A repeated
  // historical quote for an identical, already confirmed owned identity is a
  // no-op, not a new declaration and not a reason to discard independent edits.
  const current=context.messages.at(-1);
  const invalid=new Set(result.invalidServices);
  const changes=[];
  for(const item of result.changes){
    const baseline=owned.services.find(x=>x.service===item.service);
    if(current?.role==='USER'&&current.body.includes(item.evidence)){
      changes.push({...item,categoryId:baseline?.categoryId??null,previousRevision:baseline?.previousRevision??0});
    }else if(!(baseline?.capacity===item.capacity&&uuid(baseline.categoryId)
      &&Number.isSafeInteger(baseline.previousRevision)&&baseline.previousRevision>0)){
      invalid.add(item.service);
    }
  }
  return {changes,valid:result.valid&&!invalid.size,invalidServices:[...invalid]};
}

/** A validation failure is not a new business question from the assistant. */
export function workerProviderCapacityFailureMessage(invalidServices) {
  const service=invalidServices.find(label);
  return (service ? 'Nisam uspeo da potvrdim da li uslugu „'+service+'“ nudite privatno ili poslovno.'
    : 'Nisam uspeo da potvrdim podatak o privatnom ili poslovnom pružanju usluge.')
    +' Ostale jasne izmene ostaju u nacrtu.';

}
