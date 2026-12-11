import { createAiFirstTextRecorder, measureAiPhase, recordGeminiUsage } from '../_shared/aiPhaseTiming.mjs';
import { getOrCreateGeminiContextCache } from '../_shared/geminiContextCache.mjs';
import { readSupabasePublishableKey, readSupabaseServiceKey, supabaseServiceHeaders } from '../_shared/supabaseKeys.mjs';
import { aiProviderRuntimeEnabled, taxonomyIntakeEnabled } from '../_shared/taxonomyRuntimeConfig.mjs';
// New taxonomy operations have a single explicit server-side rollout owner.
import { AI_CREDITS_UNAVAILABLE, AI_DIAGNOSTICS_HEADER, AI_DIAGNOSTICS_VERSION } from '../../../src/contracts/aiAvailability.ts';
import { decodeWorkerAreas } from '../../../src/contracts/workerAreas.ts';
import { AI_PROVISIONAL_STREAM_HEADER, AI_PROVISIONAL_STREAM_VERSION } from '../../../src/contracts/aiProvisionalStream.ts';
import { createProvisionalTextRelay, provisionalUserEvidence } from '../_shared/assistantMessageStream.ts';
// Immediate/current availability is not a Worker profile field. Legacy storage is read-only.
// Distinct owned WORKER_PROFILE_V1 proposals. No task facts or canonical writes.
import { interviewVoiceInstruction } from '../_shared/interviewVoiceInstruction.mjs';
import { workerConversationInstruction } from '../_shared/workerConversationInstruction.mjs';
import { AI_TEST_LIMITS, reserveAiTestBudget } from '../_shared/aiTestBudget.ts';
import { GeminiCreditsUnavailableError, experimentalGeminiResponseSchema, geminiRequestBody, streamGeminiTask, type GeminiUsage } from '../_shared/geminiTaskStream.ts';
import { singlePassTaxonomyInstruction, withSinglePassTaxonomySchema, takeSinglePassTaxonomy, singlePassCapturePlan, singlePassCompletion, withUnresolvedSinglePassReply } from '../_shared/singlePassTaxonomy.mjs';
import { completeFirstPlan } from '../_shared/completeFirstPlan.ts';
import { preparedAiInputEnabled, readPreparedInput, readPreparedInputByIdentity, preparedRecoveryStatus, prepareAiInput, dispatchPreparedInput } from '../_shared/preparedAiInput.ts';
import { serviceExecutionInstruction } from '../_shared/serviceExecutionInstruction.mjs';
import { createResearchDeadline } from '../_shared/researchDeadline.ts';
import { readWorkerServiceModeContext, workerServiceModeSchema, workerServiceModeInstruction, workerProviderCapacitySchema, workerProviderCapacityInstruction, readWorkerProviderCapacityContext, workerProviderCapacityPromptContext, bindWorkerProviderCapacityProposals, workerProviderCapacityFailureMessage } from '../_shared/workerServiceModeContext.mjs';
import { workerAreaFailureReply } from '../_shared/workerAreaAdmission.mjs';
import { technicalResultReply } from '../_shared/technicalResultReply.ts';
import { workerAreaRequestSchema, resolveWorkerAreas, WORKER_AREA_LOOKUP_DEADLINE_MS } from '../_shared/workerAreaResolver.mjs';
import { ensureWorkerCityBoundaries } from '../_shared/workerLocalityBoundary.mjs';
import { restorePreparedCatalog, preparedCatalogEnvelope, loadFullCatalogTree, buildWorkerFullTreeTaxonomyProposals, runInBackground, getUnconsumedClarificationHint, storeClarificationHint, consumeClarificationHint } from '../_shared/backgroundTaxonomyArchitect.mjs';
import { INTERVIEW_INTENT_HEADER, INTERVIEW_INTENT_CAPABILITY, withConversationIntentSchema,
  takeConversationIntent, intentAllowsDomain, guardInterviewIntentOutput, conversationIntentHint,
  workerServiceChangesSchema, workerServiceChangesInstruction, applyWorkerServiceChanges, guardWorkerBiographyOutput } from '../_shared/conversationIntent.mjs';
import { workerConversationIntentInstruction } from '../_shared/workerConversationIntentInstruction.mjs';
declare const Deno: { env: { get(name:string):string|undefined }; serve(handler:(request:Request)=>Promise<Response>):void };

const isLiveTaxonomyIntake = (): boolean => taxonomyIntakeEnabled((key:string)=>Deno.env.get(key));

const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization,apikey,content-type,x-client-info,x-uskoci-worker-preview-stream,x-uskoci-interview-intent,x-uskoci-ai-provisional-stream',
  'Access-Control-Allow-Methods': 'POST,OPTIONS', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' };
const json = (status: number, body: unknown) => new Response(JSON.stringify(body), { status,
  headers: { ...cors, 'Content-Type': 'application/json' } });
const object = (v: unknown): Record<string, any> | null => v && typeof v === 'object' && !Array.isArray(v) ? v as Record<string, any> : null;
const id = (v: unknown): v is string => typeof v === 'string' && /^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(v);
const text = (v: unknown, max: number): v is string => typeof v === 'string' && v.trim().length > 0 && v.length <= max
  && !/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/.test(v);
const keys = (v: Record<string, any>, names: string[]) => Object.keys(v).length === names.length && names.every(k => Object.hasOwn(v, k));

async function requestText(req:Request):Promise<string>{
  const declared=req.headers.get('content-length');
  if(declared!==null&&(!/^\d+$/.test(declared)||Number(declared)>20000))throw new Error('WORKER_AI_INPUT_INVALID');
  const reader=req.body?.getReader();if(!reader)throw new Error('WORKER_AI_INPUT_INVALID');
  let expired=false;const timer=setTimeout(()=>{expired=true;void reader.cancel().catch(()=>undefined);},5000);
  let size=0,body='';const decoder=new TextDecoder('utf-8',{fatal:true});
  try{for(;;){const part=await reader.read();if(expired||req.signal.aborted)throw new Error('WORKER_AI_CANCELLED');
    if(part.done)break;size+=part.value.byteLength;if(size>20000)throw new Error('WORKER_AI_INPUT_INVALID');body+=decoder.decode(part.value,{stream:true});}
    body+=decoder.decode();if(declared!==null&&Number(declared)!==size)throw new Error('WORKER_AI_INPUT_INVALID');return body;
  }finally{clearTimeout(timer);void reader.cancel().catch(()=>undefined);}
}

async function boundedJson(url: string, init: RequestInit, maximum: number, timeout: number, signal: AbortSignal) {
  const abort = new AbortController();
  let rejectStopped: (error: Error) => void = () => {};
  const stopped = new Promise<never>((_resolve,reject)=>{rejectStopped=reject;});
  void stopped.catch(()=>undefined);
  const stop = () => { abort.abort(); rejectStopped(new Error('WORKER_AI_CANCELLED')); }, timer = setTimeout(stop, timeout);
  signal.addEventListener('abort', stop, { once: true }); if (signal.aborted) stop();
  let reader: ReadableStreamDefaultReader<Uint8Array> | undefined;
  try {
    if (abort.signal.aborted) throw new Error('WORKER_AI_CANCELLED');
    const response = await Promise.race([fetch(url, { ...init, redirect: 'error', signal: abort.signal }),stopped]);
    if (response.redirected || !response.body) throw new Error('WORKER_AI_UNAVAILABLE');
    reader = response.body.getReader(); let size = 0, body = ''; const decoder = new TextDecoder('utf-8', { fatal: true });
    for (;;) {
      const part = await Promise.race([reader.read(),stopped]); if (abort.signal.aborted) throw new Error('WORKER_AI_CANCELLED');
      if (part.done) break; size += part.value.byteLength;
      if (size > maximum) throw new Error('WORKER_AI_TOO_LARGE'); body += decoder.decode(part.value, { stream: true });
    }
    body += decoder.decode(); return { ok: response.ok, status: response.status, data: JSON.parse(body) };
  } finally { clearTimeout(timer); signal.removeEventListener('abort', stop); abort.abort(); void reader?.cancel().catch(() => undefined); }
}

export function workerProviderSchema() {
  const string = { type: 'STRING' };
  const obj = (properties: Record<string, unknown>, required: string[] = []) => ({ type: 'OBJECT', properties, ...(required.length ? { required } : {}) });
  // Only active profile inputs may come from the provider, including on R06 replay.
  return withConversationIntentSchema(obj({ assistantMessage: string, safety: { type: 'STRING', enum: ['ALLOW','CLARIFY','REVIEW','BLOCK'],
    description:'Use shared safety rules. REVIEW means a safety concern, never profile preview.' },
    serviceChanges: workerServiceChangesSchema,
    patch: obj({ displayName: string, bio: string, areaRequests: workerAreaRequestSchema })
    }, ['assistantMessage','safety','patch','serviceChanges']), true);
}

export function parseWorkerOutput(raw: unknown) {
  const value = object(raw);
  if (!value || !keys(value, ['assistantMessage','safety','patch']) || !text(value.assistantMessage,1200)
    || !['ALLOW','CLARIFY','REVIEW','BLOCK'].includes(value.safety) || !object(value.patch)
    || Object.keys(value.patch).some(k => !['displayName','bio','areaRequests'].includes(k))
    || new TextEncoder().encode(JSON.stringify(value)).byteLength > 131072) throw new Error('WORKER_AI_OUTPUT_INVALID');
  return value;
}


function workerRuntimeContext(context: Record<string, any>, now: string) {
  // The area list is the worker's territory. The legacy single location can
  // contradict it and must not become a second source of conversational facts.
  const { displayName, bio, skills, workAreas } = context.candidate;
  // The model needs human work constraints, not geocoder/source coordinates or
  // persistence identities. Keep the original context for server admission.
  const areasForModel = Array.isArray(workAreas) ? workAreas.map(area => ({
    kind: area.kind, countryCode: area.countryCode, label: area.label, city: area.city, radiusKm: area.radiusKm,
  })) : undefined;
  const personalCandidate = { displayName, bio, skills,
    ...(areasForModel ? {workAreas: areasForModel} : {}) };
  // Owner, 06.12.2026: the same rule as the NEED interview. The review is prepared and confirmed in the app; the reply never claims it.
  return `Server UTC now: ${now}. Server-owned worker profile status: ${context.profileStatus}. Owned candidate (not verified claims): ${JSON.stringify(personalCandidate)}. `
    + 'Pregled profila priprema i prikazuje aplikacija, a čuva ga i aktivira samo korisnikova potvrda: nikada ne tvrdite da je profil sačuvan, objavljen ili da je usluga aktivirana; recite koji je sledeći korak.';
}

function instruction() {
  return `${interviewVoiceInstruction()}
${workerConversationInstruction()}
${workerConversationIntentInstruction()}
${workerServiceChangesInstruction()}
WORKER INTAKE (WORKER_PROFILE_V1): friendly, capable business conversation—not onboarding paperwork. NO fixed order for services, execution mode, territory or bio. Follow shared concise conversation guidance for assistantMessage.
patch: declared changes only; omissions preserve data. Omit unchanged fields and admitted modes/declarations; recover unresolved modes per their instruction. Re-offers use serviceChanges REUSE. REVIEW/BLOCK or WORKER_FINISH: patch {}; no new service or declaration.
Keep each specialty that affects competency as a distinct service; clarify unspecified specialties before review. The bio must agree with effective services but grants no matching rights.
Signed review owns readiness; never auto-save or ask unrelated optional questions to finish. Apply independent corrections while clarifying another fact; preserve unmentioned services and keep distinct services separate.
Modes/handoff are per-service metadata, not patch fields. Country is not inferred from language. No permanent team capacity. Reuse the same catalog identity for either Serbian script and use its Latin service label. Do not invent experience, verification, ratings, priority or legal eligibility.
For ON_SITE, ask for the city and area where the person WANTS TO WORK when that work territory is missing. A BOTH service or a mixed REMOTE/ON_SITE profile still needs territory for its ON_SITE work. Keep known areas and ask only the missing extent. REMOTE-only digital work does not require a city or physical address.
ON_SITE patch.areaRequests is a COMPLETE list (any number of places, up to 200), preserving untouched areas. COUNTRY/RS: query="", radiusKm=null. REGION: query is one region code, radiusKm=null: RS-VO cela Vojvodina, RS-BG ceo Beograd (sve opštine), RS-SZ Šumadija i Zapadna Srbija, RS-JI Južna i Istočna Srbija, RS-BACKA Bačka, RS-BANAT Banat, RS-SREM Srem, or a district RS-01 Severnobački, 02 Srednjobanatski, 03 Severnobanatski, 04 Južnobanatski, 05 Zapadnobački, 06 Južnobački, 07 Sremski, 08 Mačvanski, 09 Kolubarski, 10 Podunavski, 11 Braničevski, 12 Šumadijski, 13 Pomoravski, 14 Borski, 15 Zaječarski, 16 Zlatiborski, 17 Moravički, 18 Raški, 19 Rasinski, 20 Nišavski, 21 Toplički, 22 Pirotski, 23 Jablanički, 24 Pčinjski okrug. Understand the meaning yourself (e.g. „po celoj Vojvodini“ = RS-VO, „Mačva“ = RS-08) and confirm it in the reply; regions and cities may be combined. CITY: nominative locality, radiusKm=null. RADIUS: locality + explicit 1–200 km. Novi Sad i Beograd = two CITY areas; i okolina needs km. When a same-name place was ambiguous and the person clarifies its municipality or nearby city, send query as "locality, municipality"; never invent the qualifier. Server resolves places: no coordinates/sourceRef/workAreas or simultaneous legacy patch.location. Places outside Serbia are not supported yet: explain and ask for Serbian places/all Serbia; never silently narrow or substitute a giant radius. Search radius changes do not remove service areas.
bio is the public personal introduction, never matching evidence. Ask the final choice for a new description as above. When proposing or revising it, show ONE complete concise description in assistantMessage, ask whether it suits the user, safety=CLARIFY, biographyAction=UNCHANGED, omit patch.bio. Read the current user message in the owned conversation context: use biographyAction=SET and patch.bio only when the user explicitly accepts the actual proposed description, or supplies their own complete description. Acceptance may be phrased naturally or refer to the proposal without repeating its words; use the accepted description from the conversation. A quoted example, an old description, silence, or a generic acknowledgement is not acceptance. If they request a change in their words rather than write the complete text, first show the revised proposal and seek confirmation. An explicit request to clear uses biographyAction=CLEAR and patch.bio="". A service edit alone leaves biographyAction=UNCHANGED. Preserve an explicit description choice alongside other clearly stated profile facts in the same response; use the service/area/correction intent for such combined updates. WORKER_BIO is description-only, with no additional serviceChanges, mode, area, declaration or taxonomy edit. Existing description: never silently rewrite or delete it; if confirmed service scope changes and text becomes stale, offer a targeted revision for consent. Do not ask again when the choice is known or when the user declines. Do not invent credentials, clients, promises or personal facts. User-stated equipment, vehicle and experience may be mentioned as descriptive facts only; no new profile fields. Services in the description must agree with offered/classified work; process an explicit new offer through serviceChanges and taxonomy in the same turn, never infer an offer from the bio alone. Only acknowledge a changed description when the user's explicit choice is in patch.bio; review and Save still require the existing signed confirmation.
Omit retired availabilityChange, patch.availability and patch.location; no schedules in bio.`;
}

export async function handleWorkerInterview(req: Request): Promise<Response> {
  const startedAt = Date.now();
  if (req.method === 'OPTIONS') return new Response(null,{ status:204,headers:cors });
  if (req.method !== 'POST') return json(405,{code:'METHOD_NOT_ALLOWED'});
  const url = Deno.env.get('SUPABASE_URL') ?? '', anon = readSupabasePublishableKey((name: string) => Deno.env.get(name)) ?? '', service = readSupabaseServiceKey((name: string) => Deno.env.get(name)) ?? '';
  const key = Deno.env.get('GEMINI_API_KEY') ?? '', model = Deno.env.get('GEMINI_MODEL') ?? '';
  const authorization = req.headers.get('Authorization') ?? '';
  if (!authorization.startsWith('Bearer ') || authorization.length>16384) return json(401,{code:'AUTH_REQUIRED'});
  if (!url || !anon || !service) return json(503,{code:'WORKER_AI_UNAVAILABLE'});
  let input: Record<string, any>, account: string;
  let recoveryMode: 'CHECK_PREPARED' | 'RESUME_PREPARED' | null = null;
  try {
    const body = await requestText(req);
    if (new TextEncoder().encode(body).byteLength>20000) return json(413,{code:'WORKER_AI_INPUT_INVALID'});
    const parsed=object(JSON.parse(body));
    recoveryMode=parsed?.mode==='CHECK_PREPARED'||parsed?.mode==='RESUME_PREPARED'?parsed.mode:null;
    if (!parsed || !keys(parsed,recoveryMode?['mode','conversationId','clientRequestId']:['conversationId','clientRequestId','text'])
      || !id(parsed.conversationId) || !id(parsed.clientRequestId) || !recoveryMode&&!text(parsed.text,4000))
      return json(400,{code:'WORKER_AI_INPUT_INVALID'});
    input=parsed;
  } catch { return json(400,{code:'WORKER_AI_INPUT_INVALID'}); }
  // A failed Auth transport is not malformed user input or proof of an expired session.
  try {
    const authenticated=await boundedJson(url+'/auth/v1/user',{headers:{apikey:anon,Authorization:authorization}},65536,5000,req.signal);
    if (!authenticated.ok && (authenticated.status===401 || authenticated.status===403)) return json(401,{code:'AUTH_REQUIRED'});
    if (!authenticated.ok || !id(authenticated.data?.id)) return json(503,{code:'AUTH_UNAVAILABLE'});
    account=authenticated.data.id;
  } catch { return json(503,{code:'AUTH_UNAVAILABLE'}); }
  const requestRpc=(name:string,args:Record<string,unknown>,signal:AbortSignal=req.signal,timeout=8000)=>
    // The SQL snapshot has its own 512 KiB bound; read/dispatch add an envelope.
    boundedJson(url+'/rest/v1/rpc/'+name,{method:'POST',headers:supabaseServiceHeaders(service,{'Content-Type':'application/json'}),body:JSON.stringify(args)},
      name.includes('_prepared_input_')?1048576:524288,timeout,signal);
  const rpc=async(name:string,args:Record<string,unknown>,signal=req.signal,timeout=8000)=> {
    const result=await requestRpc(name,args,signal,timeout);
    if (!result.ok) throw new Error('WORKER_AI_RPC_FAILED'); return result.data;
  };
  const identity={p_account_id:account,p_conversation_id:input.conversationId,p_client_request_id:input.clientRequestId};
  const durableInput=preparedAiInputEnabled((name:string)=>Deno.env.get(name));
  const preparedOptions={rpc:requestRpc,identity,purpose:'WORKER_CAPABILITY' as const,userText:input.text,signal:req.signal};
  let prepared: Awaited<ReturnType<typeof prepareAiInput>> | null = null;
  let preparationStarted=false, providerDispatchConfirmed=false;
  let ownedAttempt: string | null = null, retirementStarted = false;
  let research: ReturnType<typeof createResearchDeadline> | null = null;
  const fail=async()=>{
    research?.dispose();
    if(!ownedAttempt||retirementStarted)return;
    // A lost prepare/read/dispatch acknowledgement is not permission to retire
    // another invocation's snapshot. Leave it readable under the original lease.
    if(durableInput && (preparationStarted||prepared) && !providerDispatchConfirmed)return;
    retirementStarted=true;
    // SQL locks this exact turn and cannot overwrite success or clear dispatch.
    // Cleanup must not inherit a disconnected client's aborted signal.
    try { await rpc('rpc_fail_worker_ai_turn_service',{...identity,p_attempt_id:ownedAttempt},new AbortController().signal,5000); }
    catch { /* The existing durable sweep handles a lost cleanup acknowledgement. */ }
  };
  let claim: Record<string,any>, context:Record<string,any>;
  let ownedAreas: ReturnType<typeof decodeWorkerAreas> = null;
  try {
    if(recoveryMode) {
      const runtimeReady=durableInput && Deno.env.get('AI_PROVIDER')==='gemini' && model==='gemini-3.8-flash'
        && !!key && aiProviderRuntimeEnabled((name:string)=>Deno.env.get(name));
      if(!runtimeReady)return recoveryMode==='CHECK_PREPARED'
        ? json(200,preparedRecoveryStatus(identity,'UNAVAILABLE'))
        : json(409,{code:'AI_PREPARED_RECOVERY_UNAVAILABLE'});
      const saved=await readPreparedInputByIdentity({rpc:requestRpc,identity,purpose:'WORKER_CAPABILITY',signal:req.signal});
      if(recoveryMode==='CHECK_PREPARED')return json(200,preparedRecoveryStatus(identity,saved.state));
      if(saved.state!=='PREPARED'||!saved.snapshot)return json(409,{code:'AI_PREPARED_RECOVERY_UNAVAILABLE'});
      prepared=saved as Awaited<ReturnType<typeof prepareAiInput>>;
      // The journal restores IDs, never private text. Only the owned snapshot
      // supplies the exact original input and attempt for the existing decoder.
      input={...input,text:prepared.snapshot.input.userText};
      preparedOptions.userText=input.text;
      claim={acquired:false,turn:{turnId:prepared.snapshot.turnId,attemptId:prepared.snapshot.attemptId,
        conversationId:input.conversationId,clientRequestId:input.clientRequestId}};
    } else {
    const value=await rpc('rpc_claim_worker_ai_turn_service',{...identity,p_text:input.text});
    if (!object(value) || typeof value.acquired!=='boolean' || !object(value.turn) || !id(value.turn.turnId) || !id(value.turn.attemptId)
      || value.turn.conversationId!==input.conversationId || value.turn.clientRequestId!==input.clientRequestId) throw new Error('WORKER_AI_INVALID');
    claim=value;
    if(durableInput && claim.turn.state==='PROCESSING') {
      const read=await readPreparedInput(preparedOptions);
      if(read.state==='PREPARED')prepared=read as Awaited<ReturnType<typeof prepareAiInput>>;
      else if(read.state!=='ABSENT' || !claim.acquired)return json(200,claim.turn);
    }
    if (!claim.acquired && !prepared) return json(200,claim.turn);
    if(prepared && (prepared.snapshot.turnId!==claim.turn.turnId || prepared.snapshot.attemptId!==claim.turn.attemptId))
      throw new Error('WORKER_AI_INVALID');
    }
    ownedAttempt=claim.turn.attemptId;
    context=prepared ? prepared.snapshot.sourceContext : await rpc('rpc_read_worker_ai_context_service',{p_account_id:account,p_conversation_id:input.conversationId});
    if (!object(context) || context.schemaVersion!=='WORKER_PROFILE_V1' || context.accountId!==account || context.conversationId!==input.conversationId
      || context.status!=='OPEN' || context.stale!==false || !['ALLOW','CLARIFY'].includes(context.safety)
      || !object(context.candidate) || !Array.isArray(context.messages)
      || !context.messages.every((message: unknown) => {
        const row = object(message);
        return row !== null && typeof row.role === 'string';
      })) throw new Error('WORKER_AI_INVALID');
    if (Object.hasOwn(context.candidate, 'workAreas')) {
      ownedAreas=decodeWorkerAreas(context.candidate.workAreas);
      if (!ownedAreas) throw new Error('WORKER_AI_INVALID');
    }
  } catch { await fail(); return json(409,{code:recoveryMode?'AI_PREPARED_RECOVERY_NOT_CONFIRMED':'WORKER_AI_NOT_CONFIRMED'}); }
  // Configuration and reservations precede provider I/O. Failed admission is a
  // known failure; later settlement keeps dispatch and request identity intact.
  if (Deno.env.get('AI_PROVIDER')!=='gemini' || model!=='gemini-3.8-flash' || !key || !aiProviderRuntimeEnabled((name:string)=>Deno.env.get(name))) {
    try { await fail(); } catch {} return json(503,{code:'WORKER_AI_NOT_CONFIGURED'});
  }
  // Before dispatch a disconnected phone cancels the turn. After the database
  // confirms dispatch, the paid provider answer, guards and exact SQL completion
  // finish in the background (deadline, provider timeout, SQL lease/cancellation
  // still apply); the client reconciles through the existing readback.
  const providerAbort=new AbortController();
  let dispatchCommitted=false;
  const forwardClientAbort=()=>{if(!dispatchCommitted)providerAbort.abort();};
  req.signal.addEventListener('abort',forwardClientAbort,{once:true}); if(req.signal.aborted)providerAbort.abort();
  const commitDispatch=()=>{if(providerAbort.signal.aborted)return;dispatchCommitted=true;req.signal.removeEventListener('abort',forwardClientAbort);};
  research = createResearchDeadline(providerAbort.signal, startedAt);
  let singlePassActive = isLiveTaxonomyIntake();
  // Historical flag, same scoped rollout. The selected implementation now uses
  // one foreground call and reuses its catalog/decisions for local validation.
  let fullCatalog: Awaited<ReturnType<typeof loadFullCatalogTree>> | null = null;
  let pendingWorkerClarificationHint: any = null;
  if(prepared) {
    const runtime=object(prepared.snapshot.input.runtime);
    if(!runtime || !keys(runtime,['schemaVersion','singlePassActive','pendingWorkerClarificationHint','sourceContext'])
      || runtime.schemaVersion!=='R06_WORKER_RUNTIME_V1' || typeof runtime.singlePassActive!=='boolean'
      || !(runtime.pendingWorkerClarificationHint===null || object(runtime.pendingWorkerClarificationHint))) {
      research.dispose();return json(409,{code:'WORKER_AI_NOT_CONFIRMED'});
    }
    singlePassActive=runtime.singlePassActive;
    pendingWorkerClarificationHint=runtime.pendingWorkerClarificationHint;
    const catalog=prepared.snapshot.input.catalog;
    try {fullCatalog=restorePreparedCatalog(catalog);}
    catch {research.dispose();return json(409,{code:'WORKER_AI_NOT_CONFIRMED'});}
  } else if (singlePassActive) {
    pendingWorkerClarificationHint = getUnconsumedClarificationHint(input.conversationId, context.revision);
    fullCatalog = await measureAiPhase('WORKER_FULL_CATALOG', () => loadFullCatalogTree(
        (name: string, args: Record<string, unknown>, sig?: AbortSignal, t?: number) => rpc(name, args, sig ?? research!.signal, t ?? 2500),
        research.signal, { conditionalSnapshot: Deno.env.get('USKOCI_AI_CATALOG_CONDITIONAL_SNAPSHOT') === 'true' })).catch(() => null);
  }
  let serviceModeContext: ReturnType<typeof readWorkerServiceModeContext> | null = null;
  if (singlePassActive) {
    try { serviceModeContext=readWorkerServiceModeContext(context); }
    catch { await fail(); return json(503,{code:'WORKER_AI_NOT_CONFIRMED'}); }
  }
  const providerCapacityContext=Object.hasOwn(context,'providerCapacityContext')?readWorkerProviderCapacityContext(context):null;
  if(Object.hasOwn(context,'providerCapacityContext')&&!providerCapacityContext){await fail();return json(503,{code:'WORKER_AI_NOT_CONFIRMED'});}
  const providerCapacityActive=!!providerCapacityContext&&singlePassActive;
  // Cold recovery uses the database's exact provider body and owned validation
  // context. It does not reload the catalog, rebuild prompts or fetch a cache.
  let body: string;
  const needsWorkerTree = singlePassActive;
  if(prepared) body=JSON.stringify(prepared.snapshot.input.providerRequest);
  else {
  const history=context.messages.slice(-30).map((row:any)=>({role:row.role==='ASSISTANT'?'model':'user',parts:[{text:String(row.body).slice(0,4000)}]}));
  // Keep a stable instruction prefix; current owned data always follows it.
  const stableParts=[{text:instruction()}, {text:serviceExecutionInstruction('WORKER_CAPABILITY')}];
  const modeParts=serviceModeContext ? [{text:workerServiceModeInstruction()}] : [];
  const runtimePart={text:workerRuntimeContext(context,new Date().toISOString())};
  const modeContextParts=serviceModeContext ? [{text:'Server-owned service mode context: '+JSON.stringify({
    savedServices: serviceModeContext.savedServices, draftServices: serviceModeContext.draftServices,
    unresolvedServices: serviceModeContext.unresolvedServices,
  })}] : [];
  const clarificationPart = pendingWorkerClarificationHint?.ambiguityPrompt ? [{
    text: `Ranije je nedostajalo razjašnjenje: „${pendingWorkerClarificationHint.ambiguityPrompt}“. Najpre proveri da li ga je korisnik već dao u ovoj poruci. Pitaj samo ako ta poslovna činjenica još nedostaje.`
  }] : [];
  // A natural service addition/removal is decided inside this existing call,
  // not by a pre-model phrase gate. Reuse the already loaded full catalog;
  // the builder preserves unchanged owned service/category identities.
  const stableSystemParts=[...stableParts,
    ...(needsWorkerTree ? [{text:singlePassTaxonomyInstruction(fullCatalog,'WORKER_CAPABILITY')}] : []),
    ...modeParts,...(providerCapacityActive?[{text:workerProviderCapacityInstruction()}]:[])];
  const dynamicWorkerParts = [
    runtimePart,
    ...clarificationPart,
    ...modeContextParts,
    ...(providerCapacityActive && providerCapacityContext?[{text:'Server-owned provider declaration context: '+JSON.stringify(workerProviderCapacityPromptContext(providerCapacityContext))}]:[]),
  ];
  const augmentedHistory = [
    ...(dynamicWorkerParts.length ? [{
      role: 'user',
      parts: [{ text: `[KONTEKST PROFILA I VREMENA]:\n${dynamicWorkerParts.map(p => p.text).join('\n')}` }],
    }, {
      role: 'model',
      parts: [{ text: 'Interni kontekst profila primljen; nije poruka korisnika.' }],
    }] : []),
    ...history,
  ];
  const interviewSchema=needsWorkerTree ? withSinglePassTaxonomySchema(workerProviderSchema(),fullCatalog) : workerProviderSchema();
  const modeSchema=serviceModeContext ? workerServiceModeSchema(interviewSchema) : interviewSchema;
  const responseSchema=providerCapacityActive?workerProviderCapacitySchema(modeSchema):modeSchema;
  if (singlePassActive && serviceModeContext)
    responseSchema.required=[...(responseSchema.required ?? []),'serviceModeChangesJson'];
  // Share the stable WORKER instruction/catalog prefix across sessions. Keep
  // profile, history, clarification and runtime context outside the cache.
  // Keep disabled until the matching R06 cache-reference migration is applied.
  const geminiContextCacheEnabled = Deno.env.get('USKOCI_GEMINI_CONTEXT_CACHE_ENABLED') === 'true';
  const cachedContent = geminiContextCacheEnabled && needsWorkerTree && fullCatalog ? await getOrCreateGeminiContextCache({
    geminiApiKey: key, model, purpose: 'WORKER_CAPABILITY',
    catalogVersion: fullCatalog.catalogVersion,
    catalogFingerprint: fullCatalog.catalogFingerprint,
    systemInstructionParts: stableSystemParts, signal: research.signal,
  }) : null;
  body = JSON.stringify({
        ...(cachedContent ? { cachedContent } : { systemInstruction: { parts: stableSystemParts } }),
        contents: augmentedHistory,
        generationConfig: {
          temperature: 0.2,
          maxOutputTokens: AI_TEST_LIMITS.llmMaxOutputTokens,
          responseMimeType: 'application/json',
          responseSchema: experimentalGeminiResponseSchema(responseSchema, name => Deno.env.get(name)),
          thinkingConfig: {
            thinkingBudget: 0,
          },
        },
      });
  }
  if (new TextEncoder().encode(body).byteLength>AI_TEST_LIMITS.llmRequestBytes) { try { await fail(); } catch {} return json(413,{code:'WORKER_AI_CONTEXT_TOO_LARGE'}); }
  if(durableInput) {
    try {
      if(research.signal.aborted || research.remainingMs()<=0)throw new Error('WORKER_AI_CANCELLED');
      if(!prepared) {
        // Freeze the actual provider schema, including its existing wire
        // normalization, so a cold process cannot change the dispatched input.
        body=geminiRequestBody(body);
        preparationStarted=true;
        prepared=await prepareAiInput({...preparedOptions,signal:research.signal,attemptId:claim.turn.attemptId,input:{
          schemaVersion:'R06_TEXT_INPUT_V1',model,userText:input.text,providerRequest:JSON.parse(body),
          catalog:preparedCatalogEnvelope(fullCatalog),
          runtime:{schemaVersion:'R06_WORKER_RUNTIME_V1',singlePassActive,pendingWorkerClarificationHint,sourceContext:context},
        }});
      }
      const dispatched=await dispatchPreparedInput({...preparedOptions,signal:research.signal,prepared});
      if(!dispatched.dispatched) {research.dispose();return recoveryMode
        ? json(409,{code:'AI_PREPARED_RECOVERY_UNAVAILABLE'}) : json(200,claim.turn);}
      // The permission and payload were read under the same SQL command locks.
      // A lost dispatch response never reaches provider I/O on this invocation.
      providerDispatchConfirmed=true;
      commitDispatch();
      body=JSON.stringify(dispatched.snapshot!.input.providerRequest);
    } catch {research.dispose();return json(409,{code:'WORKER_AI_NOT_CONFIRMED'});}
  } else {
  try {
    if (research.signal.aborted || research.remainingMs() <= 0) throw new Error('WORKER_AI_CANCELLED');
    const reserved=await reserveAiTestBudget({supabaseUrl:url,serviceRoleKey:service,accountId:account,operationId:input.clientRequestId,kind:'LLM',signal:research.signal});
    if (!reserved.admitted || reserved.replay) { try { await fail(); } catch {} return json(503,{code:reserved.code}); }
    if (!reserved.reservationId) throw new Error('WORKER_AI_BUDGET_UNAVAILABLE');
  } catch { try { await fail(); } catch {} return json(503,{code:'WORKER_AI_BUDGET_UNAVAILABLE'}); }
  // The database commits this one dispatch before billable I/O under the same
  // account/session/key locks as cancellation. A lost ACK never grants a retry.
  try {
    const dispatched=await rpc('rpc_dispatch_worker_ai_turn_service',{...identity,p_attempt_id:claim.turn.attemptId},research.signal);
    const t=object(dispatched?.turn);
    if (!object(dispatched)||!keys(dispatched,['dispatched','turn'])||typeof dispatched.dispatched!=='boolean'||!t
      ||!keys(t,['turnId','conversationId','clientRequestId','attemptId','state','retryAllowed','authoritative'])
      ||t.turnId!==claim.turn.turnId||t.attemptId!==claim.turn.attemptId||t.conversationId!==input.conversationId
      ||t.clientRequestId!==input.clientRequestId||!['PROCESSING','UNKNOWN_OUTCOME','FAILED','SUCCEEDED'].includes(t.state)
      ||t.retryAllowed!==false||t.authoritative!==true||(dispatched.dispatched&&t.state!=='PROCESSING')) throw new Error('WORKER_AI_INVALID');
    if (!dispatched.dispatched) { research.dispose(); return json(200,t); }
    commitDispatch();
  } catch { await fail(); return json(409,{code:'WORKER_AI_NOT_CONFIRMED'}); }
  }
  if(!dispatchCommitted){research.dispose();req.signal.removeEventListener('abort',forwardClientAbort);return json(409,{code:'WORKER_AI_NOT_CONFIRMED'});}
  // Versioned opt-in: older APKs retain completed-only text instead of an unverified preview.
  const wantsIntent=!recoveryMode&&req.headers.get(INTERVIEW_INTENT_HEADER)===INTERVIEW_INTENT_CAPABILITY;
  const wantsProvisional=req.headers.get(AI_PROVISIONAL_STREAM_HEADER)===AI_PROVISIONAL_STREAM_VERSION;
  // Client disconnect only stops event delivery. The dispatched provider call
  // keeps its own deadline so its paid answer can still be completed in SQL.
  const abort=new AbortController(),stop=()=>{abort.abort();}; req.signal.addEventListener('abort',stop,{once:true}); if(req.signal.aborted)stop();
  const encoder=new TextEncoder(); let sequence=0;
  const stream=new ReadableStream<Uint8Array>({
    start(controller) {
      const work=(async()=>{
      const recordStreamDelivery=createAiFirstTextRecorder('WORKER',startedAt,'STREAM_DELIVERY');
      const send=(kind:string,extra:Record<string,unknown>={})=> {
        // A gone client is not a failed turn: delivery stops, completion continues.
        if (abort.signal.aborted) return;
        controller.enqueue(encoder.encode('data: '+JSON.stringify({conversationId:input.conversationId,clientRequestId:input.clientRequestId,
          turnId:claim.turn.turnId,attemptId:claim.turn.attemptId,sequence:++sequence,kind,...extra})+'\n\n'));
        if(kind==='text_delta') recordStreamDelivery(extra.text);
      };
      const usage:{value:GeminiUsage|null}={value:null};
      const responseProperties = JSON.parse(body)?.generationConfig?.responseSchema?.properties;
      const intentKinds = responseProperties?.conversationIntent?.properties?.kind?.enum;
      const semanticBioSupported = Array.isArray(intentKinds) && intentKinds.includes('WORKER_BIO');
      // Compact transport moves enums into descriptions; the frozen field shape
      // identifies this contract while the shared guard validates its value.
      const independentBiographySupported = responseProperties?.biographyAction?.type === 'STRING';
      const analyzeOutput = (raw: string) => {
        let output:Record<string,any>;
        let serviceModeChangesJson: unknown;
        let providerCapacityChangesJson: unknown;
        let taxonomyDecisions: any[] = [];
        let intentDecision: ReturnType<typeof takeConversationIntent>;
        let intentAllowsChanges=false, serviceChangesValid=false, finishRequested=false, biographyAuthorized=false;
        let outputStage: 'JSON'|'INTENT'|'OUTPUT'|'SERVICES' = 'JSON';
        try {
          const providerOutput = JSON.parse(raw);
          outputStage='INTENT';
          intentDecision=takeConversationIntent(providerOutput,input.text);
          if (!semanticBioSupported && intentDecision.intent.kind === 'WORKER_BIO')
            intentDecision={...intentDecision,valid:false,intent:{kind:'UNCLEAR',evidence:''}};
          const guarded=guardInterviewIntentOutput(intentDecision.output,intentDecision,'WORKER');
          const extracted = needsWorkerTree ? takeSinglePassTaxonomy(guarded,fullCatalog) : {output:guarded,decisions:[]};
          taxonomyDecisions = extracted.decisions;
          const {serviceChanges,providerCapacityChangesJson:capacityRaw,...parsed} = extracted.output;
          providerCapacityChangesJson=capacityRaw;
          let classified = parsed;
          if (serviceModeContext && object(parsed)) {
            const {serviceModeChangesJson:changes,...remaining}=parsed;
            serviceModeChangesJson=changes; classified=remaining;
          }
          outputStage='OUTPUT';
          output=parseWorkerOutput(classified);
          intentAllowsChanges=intentAllowsDomain(intentDecision,'WORKER') && ['ALLOW','CLARIFY'].includes(output.safety);
          finishRequested = intentAllowsChanges && intentDecision.intent.kind === 'WORKER_FINISH';
          if (finishRequested) {
            // The finish turn cannot authorize new facts or modes. The builder
            // carries previously owned choices into this review revision.
            output={...output,patch:{}};
            serviceModeChangesJson='[]';
            providerCapacityChangesJson='[]';
            serviceChangesValid=true;
          } else if(intentAllowsChanges) {
            outputStage='SERVICES';
            let servicePlan=serviceChanges;
            if (semanticBioSupported) {
              const isBio=intentDecision.intent.kind==='WORKER_BIO';
              const emptyChanges=(value: unknown) => {
                if (value===undefined) return true;
                try { const parsed=typeof value==='string'?JSON.parse(value):value; return Array.isArray(parsed)&&parsed.length===0; }
                catch { return false; }
              };
              const bio=guardWorkerBiographyOutput(output,intentDecision,context.candidate.bio,
                isBio && (!emptyChanges(serviceChanges)||!emptyChanges(serviceModeChangesJson)||!emptyChanges(providerCapacityChangesJson)||!emptyChanges(taxonomyDecisions)),
                independentBiographySupported);
              output=bio.output;
              biographyAuthorized=bio.authorized && independentBiographySupported;
              if(isBio) {
                servicePlan=[]; serviceModeChangesJson='[]'; providerCapacityChangesJson='[]'; taxonomyDecisions=[];
              }
            }
            const services=applyWorkerServiceChanges(output,servicePlan,context.candidate,input.text,intentDecision);
            output=services.output; serviceChangesValid=services.valid;
            if(!serviceChangesValid) { serviceModeChangesJson='[]'; taxonomyDecisions=[]; }
            // Availability is retired; no legacy calendar mutations or follow-up questions.
            // The area resolver validates its own field below, so an invalid
            // area cannot erase another independently admitted profile edit.
            // Description-only turns cannot propose an area edit.
          }
        } catch (error) {
          // Closed diagnostics distinguish a completed paid response from a
          // rejected local shape. Never log raw errors, keys, values or quotes;
          // this does not normalize output, grant a retry or acknowledge a save.
          const code=outputStage==='JSON' ? 'JSON_SYNTAX'
            : outputStage==='OUTPUT' && error instanceof Error && error.message==='WORKER_AI_OUTPUT_INVALID'
              ? 'OUTPUT_SHAPE' : 'GATE_FAILED';
          try { console.warn('WORKER_OUTPUT_GATE',outputStage,code); } catch { /* Diagnostics cannot change the outcome. */ }
          throw new Error('WORKER_AI_INVALID');
        }
        return {output,serviceModeChangesJson,providerCapacityChangesJson,taxonomyDecisions,intentDecision,intentAllowsChanges,serviceChangesValid,finishRequested,biographyAuthorized};
      };

      try {
        send('accepted');
        // First-text latency is measured internally. Only opted-in clients receive
        // provisional deltas; they are never persisted and the final replaces them.
        const recordFirstText=createAiFirstTextRecorder('WORKER',startedAt);
        const relay=createProvisionalTextRelay({
          enabled:wantsProvisional,said:provisionalUserEvidence(context.messages,input.text),
          current:()=>!abort.signal.aborted,recordFirstText,
          emit:text=>send('text_delta',{text,provisional:true}),
        });
        const raw=await measureAiPhase('PROVIDER', () => streamGeminiTask({url:`https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:streamGenerateContent?alt=sse`,
          key,body,signal:research!.signal,purpose:'WORKER',onText:relay.onText,projectUrl:Deno.env.get('SUPABASE_URL'),onTextComplete:relay.onTextComplete,
          onUsage:value=>{usage.value=value;},
          onUsageDetails:details=>recordGeminiUsage('WORKER',model,'SSE',details),timeoutMs:30000}));
        const {output: preparedOutput,serviceModeChangesJson,providerCapacityChangesJson,taxonomyDecisions,intentDecision,intentAllowsChanges,serviceChangesValid,finishRequested,biographyAuthorized} = analyzeOutput(raw);
        let output = preparedOutput;
        let areaCheckFailed = false;
        let areaFailure: {code: string; place?: string} | null = null;
        research!.dispose();
        // The answer is complete. A disconnected phone must not cancel its
        // bounded persistence; explicit cancellation is still checked by SQL.
        const completionSignal=new AbortController().signal;
        if(Object.hasOwn(output.patch,'areaRequests')){
          const {areaRequests,...independent}=output.patch;
          output={...output,patch:independent};
          if(['ALLOW','CLARIFY'].includes(output.safety)){
            try{
              const areaDeadline=Date.now()+WORKER_AREA_LOOKUP_DEADLINE_MS;
              const workAreas=await resolveWorkerAreas(areaRequests,{token:Deno.env.get('LOCATIONIQ_ACCESS_TOKEN'),requestJson:boundedJson,signal:completionSignal,
                ownedAreas:ownedAreas??[]});
              await ensureWorkerCityBoundaries(workAreas,{
                token:Deno.env.get('LOCATIONIQ_ACCESS_TOKEN'),requestJson:boundedJson,signal:completionSignal,deadlineAt:areaDeadline,
                readReferences:(refs:string[],timeout:number)=>rpc('rpc_read_locality_boundaries_service',{p_source_refs:refs},completionSignal,timeout),
                storeReference:(reference:{sourceRef:string;countryCode:string;localityType:string;geometry:unknown},timeout:number)=>
                  rpc('rpc_store_locality_boundary_service',{p_source_ref:reference.sourceRef,p_country_code:reference.countryCode,
                    p_locality_type:reference.localityType,p_geometry:reference.geometry},completionSignal,timeout),
              });
              // Territory is structured profile data, not a server-authored biography.
              // Preserve an independent model/user bio edit verbatim; never synthesize one.
              output={...output,patch:{...independent,workAreas}};
            }catch(error){
              areaCheckFailed = true;
              const {bio:_unresolvedAreaBio,...areaIndependent}=independent;
              const code=error instanceof Error?error.message:'WORKER_AREA_UNAVAILABLE';
              const place=(error as {place?:unknown})?.place as string|undefined;
              areaFailure={code,place};
              output={...output,safety:'CLARIFY',patch:biographyAuthorized ? independent : areaIndependent,
                assistantMessage:workerAreaFailureReply(code,place)};
            }
          }
        }
        // REVIEW/BLOCK freeze the candidate in the database. Keep a valid,
        // self-marked truthful provider explanation, as the Need interview
        // already does; older or unsafe replies retain the bounded fallback.
        if (output.safety==='REVIEW' || output.safety==='BLOCK') {
          output={...output,patch:{},...(intentDecision.valid && intentDecision.replySafe ? {} : {
            assistantMessage:output.safety==='REVIEW'
              ? 'Ovaj predlog je označen za dodatnu proveru i ne može da se sačuva. Nacrt nije promenjen.'
              : 'Ovaj zahtev ne mogu da prihvatim i nacrt nije promenjen. Ako nudite neku drugu uslugu, slobodno je opišite.'})};
        }
        let builtTaxonomy: any = null;
        if (singlePassActive && intentAllowsChanges && serviceChangesValid && ['ALLOW','CLARIFY'].includes(output.safety)) {
          const effectiveSkills = output.patch.skills ?? context.candidate?.skills ?? [];
          // Classification is already in the one paid reply. Validate it against
          // owned draft identities and technical catalog data; never start a second model here.
          // Every completed answer advances the draft revision, including a
          // bio-only edit. Carry current owned IDs forward even when no fresh
          // model decision is needed; the pure builder revalidates them against
          // this catalog and never restores removed services or grants consent.
          if (Array.isArray(effectiveSkills) && effectiveSkills.length > 0) {
            // Local validation of the already paid response; no background provider.
            builtTaxonomy = await measureAiPhase('WORKER_TAXONOMY_VALIDATE', () => buildWorkerFullTreeTaxonomyProposals({
              suppliedCatalog: fullCatalog,
              suppliedDecisions: taxonomyDecisions,
              skills: effectiveSkills,
              serviceModeContext: context.serviceModeContext,
              serviceModeChangesJson,
              conversationId: input.conversationId,
              // The completed turn increments the durable worker candidate once.
              draftRevision: context.revision + 1,
            })).catch(() => null);
          }
        }
        let catalogCaptureIssue: string | null = null;
        const taxonomyPlan = singlePassCapturePlan(builtTaxonomy, fullCatalog, (code: string) => { catalogCaptureIssue = code; });
        // Capacity admission is local and independent of area/mode reply wording.
        // Know whether its failure will replace that wording before reserving another model call.
        // Capacity is admitted against the effective owned skills. A rejected
        // service edit cannot erase a separate current-user declaration for a
        // service that was already offered; the binder and SQL check its exact
        // service identity, evidence and revision independently.
        const capacity=providerCapacityActive&&providerCapacityContext&&intentAllowsChanges&&!finishRequested
          && ['ALLOW','CLARIFY'].includes(output.safety)
          ? bindWorkerProviderCapacityProposals(providerCapacityChangesJson,{messages:context.messages},output.patch.skills??context.candidate.skills,providerCapacityContext)
          : null;
        if (areaFailure) {
          // Wait for the local catalog check before paying for area wording that its final reply would replace.
          // An outage stays a technical status; failure of this call keeps the structured server reply.
          const informed=['WORKER_AREA_UNRESOLVED','WORKER_AREA_AMBIGUOUS','WORKER_AREA_INVALID'].includes(areaFailure.code)
            && capacity?.valid!==false
            && !(catalogCaptureIssue==='EXISTING_CATALOG_LABEL_REQUIRES_ID'&&intentAllowsChanges&&serviceChangesValid
              && ['ALLOW','CLARIFY'].includes(output.safety))
            ? await measureAiPhase('WORKER_AREA_REPLY',()=>technicalResultReply({apiKey:key,model,supabaseUrl:url,serviceRoleKey:service,
              accountId:account,clientRequestId:input.clientRequestId,history:context.messages,userText:input.text,
              result:{operation:'WORKER_AREA',code:areaFailure.code,place:areaFailure.place},signal:completionSignal,
              recordUsage:(operationId,u)=>{void runInBackground(rpc('rpc_ai_test_record_usage_service',{p_operation_id:operationId,p_model:model,
                p_prompt_tokens:u.promptTokens,p_output_tokens:u.outputTokens,p_total_tokens:u.totalTokens},new AbortController().signal,3000).catch(()=>{}));}}))
            : null;
          if(informed) output={...output,assistantMessage:informed};
        }
        const invalidModeFailure=builtTaxonomy?.failures?.find((failure: any) => failure.code === 'WORKER_MODE_REQUEST_INVALID');
        const invalidModeRequest=!!invalidModeFailure;
        if (invalidModeRequest) {
          const {bio: _unconfirmedModeBio, ...independent}=output.patch;
          // The rejected structured change is a technical result, not a reason
          // to classify Serbian wording with a server-side question regex.
          // An area failure already has one correction reply for this turn.
          const modeReply=!areaCheckFailed && capacity?.valid!==false
            && !(catalogCaptureIssue==='EXISTING_CATALOG_LABEL_REQUIRES_ID'&&intentAllowsChanges&&serviceChangesValid
              && ['ALLOW','CLARIFY'].includes(output.safety))
            ? await measureAiPhase('WORKER_MODE_REPLY',()=>technicalResultReply({apiKey:key,model,supabaseUrl:url,serviceRoleKey:service,
              accountId:account,clientRequestId:input.clientRequestId,history:context.messages,userText:input.text,
              result:{operation:'WORKER_MODE',service:invalidModeFailure.service},signal:completionSignal,
              recordUsage:(operationId,u)=>{void runInBackground(rpc('rpc_ai_test_record_usage_service',{p_operation_id:operationId,p_model:model,
                p_prompt_tokens:u.promptTokens,p_output_tokens:u.outputTokens,p_total_tokens:u.totalTokens},new AbortController().signal,3000).catch(()=>{}));}}))
            : null;
          output={...output,patch:biographyAuthorized ? output.patch : independent,
            assistantMessage:areaCheckFailed ? `${output.assistantMessage} Promena načina rada ili predaje takođe nije potvrđena.`
              : modeReply??'Promena načina rada ili predaje nije potvrđena. Ostali jasni podaci ostaju u nacrtu.'};
        }
        if (singlePassActive && intentAllowsChanges && serviceChangesValid && (output.patch.skills ?? context.candidate?.skills ?? []).length > 0)
          output = withUnresolvedSinglePassReply(output, builtTaxonomy, taxonomyPlan);
        if (builtTaxonomy?.proposals?.length && !taxonomyPlan) console.info('WORKER_TAXONOMY_HINT_CAPTURE', 'PAYLOAD_UNAVAILABLE');
        // Requires the paired LOCAL_ONLY SQL candidate's reviewed promotion.
        // An absent RPC/lost ACK never triggers a split write or another model.
        const completionRpc=taxonomyPlan ? 'rpc_complete_worker_ai_turn_with_first_plan_service' : 'rpc_complete_worker_ai_turn_service';
        let completionOutput=output;
        if(capacity){
          if(!capacity.valid){const {bio:_unconfirmedCapacityBio,...rest}=output.patch;output={...output,patch:biographyAuthorized ? output.patch : rest,
            safety:'CLARIFY',assistantMessage:workerProviderCapacityFailureMessage(capacity.invalidServices)};}
          completionOutput={...output,providerCapacityChanges:capacity.changes};
        }
        if (intentDecision.replyClaimed
          && (!intentAllowsChanges || completionOutput.assistantMessage===intentDecision.output?.assistantMessage)
          && ['ALLOW','CLARIFY'].includes(output.safety)
          // A known catalog refusal writes the final reply below; do not pay for wording it replaces.
          && !(catalogCaptureIssue==='EXISTING_CATALOG_LABEL_REQUIRES_ID'&&intentAllowsChanges&&serviceChangesValid)) {
          // This bounded correction changes prose only. Valid draft proposals
          // remain separate from the signed Save/activation operation.
          const draftChangesAllowed=Object.keys(completionOutput.patch).length>0
            || Array.isArray(completionOutput.providerCapacityChanges) && completionOutput.providerCapacityChanges.length>0
            || typeof serviceModeChangesJson==='string' && serviceModeChangesJson!=='[]';
          const informed = await measureAiPhase('WORKER_INTENT_REPLY', () => technicalResultReply({apiKey:key,model,supabaseUrl:url,serviceRoleKey:service,
            accountId:account,clientRequestId:input.clientRequestId,history:context.messages,userText:input.text,
            result:{operation:'INTERVIEW_INTENT',domain:'WORKER',...(draftChangesAllowed?{draftChangesAllowed:true}:{})},signal:completionSignal,
            recordUsage:(operationId,u)=>{void runInBackground(rpc('rpc_ai_test_record_usage_service',{p_operation_id:operationId,p_model:model,
              p_prompt_tokens:u.promptTokens,p_output_tokens:u.outputTokens,p_total_tokens:u.totalTokens},new AbortController().signal,3000).catch(()=>{}));}}));
          if (informed) completionOutput={...completionOutput,assistantMessage:informed};
          else if (intentAllowsChanges) {
            if (draftChangesAllowed) throw new Error('AI_REPLY_UNPERFORMED_ACTION');
            completionOutput={...completionOutput,assistantMessage:'Radni profil nije promenjen. Možete ga pregledati pre potvrde čuvanja.'};
          }
        }
        if(catalogCaptureIssue==='EXISTING_CATALOG_LABEL_REQUIRES_ID'&&intentAllowsChanges&&serviceChangesValid
          &&['ALLOW','CLARIFY'].includes(completionOutput.safety)){
          const informed=await measureAiPhase('WORKER_CATALOG_REPLY',()=>technicalResultReply({apiKey:key,model,supabaseUrl:url,serviceRoleKey:service,
            accountId:account,clientRequestId:input.clientRequestId,history:context.messages,userText:input.text,
            result:{operation:'CATALOG_CAPTURE',domain:'WORKER',code:'EXISTING_CATALOG_LABEL_REQUIRES_ID'},signal:completionSignal,
            recordUsage:(operationId,u)=>{void runInBackground(rpc('rpc_ai_test_record_usage_service',{p_operation_id:operationId,p_model:model,
              p_prompt_tokens:u.promptTokens,p_output_tokens:u.outputTokens,p_total_tokens:u.totalTokens},new AbortController().signal,3000).catch(()=>{}));}}));
          completionOutput={...completionOutput,safety:'CLARIFY',assistantMessage:informed??
            'Predlog kategorije za ovu veštinu nije potvrđen. Možete nastaviti da uređujete nacrt profila; klasifikacija ostaje nerešena.'};
        }
        const completionArgs={...identity,p_attempt_id:claim.turn.attemptId,p_output:completionOutput,
          ...(taxonomyPlan ? {p_taxonomy_plan:taxonomyPlan} : {})};
        const decodeCompletion=(envelope:unknown)=>{
          const turn=taxonomyPlan ? singlePassCompletion(envelope) : object(envelope);
          if (!object(turn)||!keys(turn,['turnId','conversationId','clientRequestId','attemptId','state','retryAllowed','authoritative'])
            ||turn.state!=='SUCCEEDED'||turn.retryAllowed!==false||turn.authoritative!==true
            ||turn.turnId!==claim.turn.turnId||turn.attemptId!==claim.turn.attemptId
            ||turn.conversationId!==input.conversationId||turn.clientRequestId!==input.clientRequestId) throw new Error('WORKER_AI_INVALID');
          return turn;
        };
        const turn=await measureAiPhase('WORKER_COMPLETE', async()=>taxonomyPlan
          ? completeFirstPlan({rpc:requestRpc,writer:completionRpc,args:completionArgs,decode:decodeCompletion})
          : decodeCompletion(await rpc(completionRpc,completionArgs,completionSignal)));
        if (turn.state === 'SUCCEEDED' && intentAllowsChanges && serviceChangesValid && intentDecision.intent.kind!=='WORKER_BIO' && pendingWorkerClarificationHint?.service) {
          // Consumption belongs to the confirmed turn, not the classifier's budget.
          consumeClarificationHint(input.conversationId, context.revision, pendingWorkerClarificationHint.service);
        }
        if (turn.state === 'SUCCEEDED' && builtTaxonomy?.clarifications?.length) {
          const hint = builtTaxonomy.clarifications[0];
          try {
            if (!storeClarificationHint(hint.conversationId, hint.draftRevision, hint))
              console.warn('WORKER_TAXONOMY_HINT_STORE', 'UNAVAILABLE');
          } catch { /* Advisory hint failure cannot change the confirmed turn. */ }
        }
        if(!abort.signal.aborted){
          // Legacy clients get the verified text after output guards and the exact SQL
          // completion receipt. Opted-in clients replace their preview from the final readback.
          if(!wantsProvisional)send('text_delta',{text:completionOutput.assistantMessage});
          const intentHint=conversationIntentHint(intentDecision,output.safety,'WORKER');
          send('final',{turn,...(wantsIntent && intentHint ? {conversationIntent:intentHint} : {})});
        }
      } catch (error) { await fail(); if(!abort.signal.aborted) { try { send('safe_error',{code:
        req.headers.get(AI_DIAGNOSTICS_HEADER)===AI_DIAGNOSTICS_VERSION && error instanceof GeminiCreditsUnavailableError
          ? AI_CREDITS_UNAVAILABLE : 'AI_TURN_NOT_CONFIRMED'}); } catch {} } }
      finally {
        research?.dispose();
        // Completed provider usage remains payable after invalid output or a
        // disconnected client. Unknown/incomplete usage retains its reservation.
        if (usage.value) {
          const usageVal = usage.value;
          const recordUsage = async () => {
            try { await rpc('rpc_ai_test_record_usage_service',{p_operation_id:input.clientRequestId,p_model:model,
              p_prompt_tokens:usageVal.promptTokens,p_output_tokens:usageVal.outputTokens,p_total_tokens:usageVal.totalTokens},new AbortController().signal,3000); } catch {}
          };
          void runInBackground(recordUsage());
        }
        req.signal.removeEventListener('abort',stop); req.signal.removeEventListener('abort',forwardClientAbort);
        if(!abort.signal.aborted) { try {controller.close();}catch{} } abort.abort();
      }
      })();
      void runInBackground(work);
      return work;
    }, cancel(){stop();req.signal.removeEventListener('abort',stop);}
  });
  return new Response(stream,{headers:{...cors,'Content-Type':'text/event-stream; charset=utf-8','Cache-Control':'no-store','X-Accel-Buffering':'no'}});
}
Deno.serve(handleWorkerInterview);
