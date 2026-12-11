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
  return { ...schema, properties: { ...schema.properties, serviceModeChangesJson: { type: 'STRING' } } };
}

export function workerServiceModeInstruction(context, includeContext = true, includeClassification = true) {
  return 'Per-service modes/handoff: draftServices replace savedServices for that service; otherwise preserve owned choices. No change or activation from catalog modes or unrelated edits. serviceModeChangesJson is a STRING array of {service,modes,handoff?}, or "[]" for no change. service exactly matches an offered skill; modes is the COMPLETE intended REMOTE/ON_SITE set. No quote or citation is required. '
    + 'Interpret a short answer about execution mode from the actual conversation and identify the one service it concerns. If that service or the intended mode is unclear, ask naturally; never assign a mode to another service. Return the selected set; no new handoff from a short answer. Obvious initial work establishes mode without asking; include an entry for each newly offered service. '
    + 'handoff requires REMOTE; handoff-only changes preserve modes and omission preserves handoff. '
    + (includeClassification ? 'Its handoff must equal the new REMOTE classification proposal. ' : 'Declare handoff here once; the server attaches it to classification. ')
    + 'Unchanged owned choices need no repeated declaration. Emit a mode change only when the current user turn offers a new service or changes its mode/handoff, including a short answer to the preceding scoped question. Do not replay historical choices during unrelated edits. WORKER_BIO and WORKER_FINISH return []; an unresolved service still needs a clear choice before Save. Never extend an old group answer to later additions, infer consent from assistant/catalog/bio, or default BOTH. Ask only for genuinely unclear execution. '
    + (includeClassification ? 'Keep classificationShadowJson full snapshot consistent with these choices. ' : '')
    + 'Draft until explicit Save.'
    + (includeContext ? ' Server-owned service mode context: ' + JSON.stringify(context) + '.' : '');
}

/** Structural admission only. The signed review and Save authorize a mode change. */
export function inspectWorkerModeRequests(serviceModeChangesJson, offered) {
  let changes = [];
  // Parse once for both accepted requests and rejected declarations. An invalid
  // declaration must not disappear and look like an unrelated profile edit.
  if (typeof serviceModeChangesJson === 'string' && serviceModeChangesJson.trim() !== '') {
    if (new TextEncoder().encode(serviceModeChangesJson).byteLength > MODE_CHANGES_BYTES)
      return { requests: new Map(), invalidServices: new Set(offered.keys()) };
    try {
      const value = JSON.parse(serviceModeChangesJson);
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
  return {...schema, properties:{...schema.properties, providerCapacityChangesJson:{type:'STRING'}},
    required:[...new Set([...(schema.required??[]),'providerCapacityChangesJson'])]};
}

export function workerProviderCapacityInstruction() {
  return 'Per-service declaration, not verification: PRIVATE = outside business/professional activity; BUSINESS = in the course of such activity (trader); UNKNOWN = unresolved, never a declaration. Never infer it from work, price, experience, frequency, company name, tools or execution mode. '
    + 'Use owned saved/draft declarations; preserve unmentioned ones. New or replaced services need their own explicit declaration; an earlier group answer does not cover later additions. Latest clear correction wins. No APR/identity verification claim. '
    + 'providerCapacityChangesJson is a STRING JSON array of {service,capacity,evidence}, or "[]" if none. service exactly matches an effective offered skill; capacity PRIVATE/BUSINESS; verbatim CURRENT USER evidence in original script. Short replies require the immediately preceding scoped question; one explicit quote may cover clearly identified services. No invented consent. WORKER_BIO returns no capacity changes. Never put capacity in bio, taxonomy or mode. '
    + 'Ask naturally only for missing/ambiguous declarations. If the user moves on after being asked, address the new detail without repeating the question. Ask again for unresolved services when they want review/finish, when nothing else is missing, or a new service needs its declaration and you have not asked since. Required before Save; no readiness claim with missing declarations. Signed review and explicit Save remain authoritative; no automatic activation.';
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
  if(typeof raw!=='string'||raw.length>2000*WORKER_SERVICE_LIMIT) return invalidAll();
  let rows;
  try { rows=JSON.parse(raw); } catch { return invalidAll(); }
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
