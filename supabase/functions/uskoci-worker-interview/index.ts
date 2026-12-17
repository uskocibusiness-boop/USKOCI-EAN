import { verifyAccessToken } from '../_shared/localJwt.ts';
import { interviewInstruction, interviewSchemaDescriptions } from '../_shared/interviewInstructions.mjs';
import { createAiFirstTextRecorder, measureAiPhase, recordGeminiUsage, recordPromptShape } from '../_shared/aiPhaseTiming.mjs';
import { readSupabasePublishableKey, readSupabaseServiceKey, supabaseServiceHeaders } from '../_shared/supabaseKeys.mjs';
import { aiProviderRuntimeEnabled, taxonomyIntakeEnabled } from '../_shared/taxonomyRuntimeConfig.mjs';
// New taxonomy operations have a single explicit server-side rollout owner.
import { AI_CREDITS_UNAVAILABLE, AI_DIAGNOSTICS_HEADER, AI_DIAGNOSTICS_VERSION } from '../../../src/contracts/aiAvailability.ts';
import { decodeWorkerAreas } from '../../../src/contracts/workerAreas.ts';
// Immediate/current availability is not a Worker profile field. Legacy storage is read-only.
// Distinct owned WORKER_PROFILE_V1 proposals. No task facts or canonical writes.
import { AI_TEST_LIMITS, reserveAiTestBudget } from '../_shared/aiTestBudget.ts';
import { GeminiCreditsUnavailableError, INTERVIEW_MODEL, interviewGenerationConfig, streamGeminiTask, type GeminiUsage } from '../_shared/geminiTaskStream.ts';
import { singlePassTaxonomyInstruction, withSinglePassTaxonomySchema, takeSinglePassTaxonomy, singlePassCapturePlan, singlePassCompletion, catalogCaptureFailureReply } from '../_shared/singlePassTaxonomy.mjs';
import { completeFirstPlan } from '../_shared/completeFirstPlan.ts';
import { createResearchDeadline } from '../_shared/researchDeadline.ts';
import { readWorkerServiceModeContext, workerServiceModeSchema, workerProviderCapacitySchema, readWorkerProviderCapacityContext, workerProviderCapacityPromptContext, bindWorkerProviderCapacityProposals, workerProviderCapacityFailureMessage } from '../_shared/workerServiceModeContext.mjs';
import { workerAreaFailureReply } from '../_shared/workerAreaAdmission.mjs';
import { areaResultReply } from '../_shared/areaResultReply.ts';
import { workerAreaRequestSchema, resolveWorkerAreas, WORKER_AREA_LOOKUP_DEADLINE_MS } from '../_shared/workerAreaResolver.mjs';
import { ensureWorkerCityBoundaries } from '../_shared/workerLocalityBoundary.mjs';
import { loadFullCatalogTree, buildWorkerFullTreeTaxonomyProposals, runInBackground, getUnconsumedClarificationHint, storeClarificationHint, consumeClarificationHint } from '../_shared/backgroundTaxonomyArchitect.mjs';
import { withConversationIntentSchema, takeConversationIntent, guardInterviewIntentOutput,
  workerServiceChangesSchema, applyWorkerServiceChanges, guardWorkerBiographyOutput } from '../_shared/conversationIntent.mjs';
declare const Deno: { env: { get(name:string):string|undefined }; serve(handler:(request:Request)=>Promise<Response>):void };

const isLiveTaxonomyIntake = (): boolean => taxonomyIntakeEnabled((key:string)=>Deno.env.get(key));

const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization,apikey,content-type,x-client-info,x-uskoci-interview-intent',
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
    patch: obj({ bio: string, areaRequests: workerAreaRequestSchema })
    }, ['assistantMessage','safety','patch','serviceChanges']), true);
}

export function parseWorkerOutput(raw: unknown) {
  const value = object(raw);
  // The account name belongs to personal data; a name the model still proposes is dropped, not saved in the draft.
  const patch = value ? object(value.patch) : null;
  if (value && patch && Object.hasOwn(patch, 'displayName')) { const { displayName: _name, ...rest } = patch; value.patch = rest; }
  if (!value || !keys(value, ['assistantMessage','safety','patch']) || !text(value.assistantMessage,1200)
    || !['ALLOW','CLARIFY','REVIEW','BLOCK'].includes(value.safety) || !object(value.patch)
    || Object.keys(value.patch).some(k => !['bio','areaRequests'].includes(k))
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
    + 'Aplikacija priprema pregled prema trenutnom stanju; navedite sledeći korak kada je korisno.';
}

function instruction() {
  return interviewInstruction('WORKER_CAPABILITY');
}

export async function handleWorkerInterview(req: Request): Promise<Response> {
  const startedAt = Date.now();
  if (req.method === 'OPTIONS') return new Response(null,{ status:204,headers:cors });
  if (req.method !== 'POST') return json(405,{code:'METHOD_NOT_ALLOWED'});
  const url = Deno.env.get('SUPABASE_URL') ?? '', anon = readSupabasePublishableKey((name: string) => Deno.env.get(name)) ?? '', service = readSupabaseServiceKey((name: string) => Deno.env.get(name)) ?? '';
  const key = Deno.env.get('GEMINI_API_KEY') ?? '', model = INTERVIEW_MODEL;
  const authorization = req.headers.get('Authorization') ?? '';
  if (!authorization.startsWith('Bearer ') || authorization.length>16384) return json(401,{code:'AUTH_REQUIRED'});
  if (!url || !anon || !service) return json(503,{code:'WORKER_AI_UNAVAILABLE'});
  let input: Record<string, any>, account: string;
  try {
    const body = await requestText(req);
    if (new TextEncoder().encode(body).byteLength>20000) return json(413,{code:'WORKER_AI_INPUT_INVALID'});
    const parsed=object(JSON.parse(body));
    if (!parsed || !keys(parsed,['conversationId','clientRequestId','text'])
      || !id(parsed.conversationId) || !id(parsed.clientRequestId) || !text(parsed.text,4000))
      return json(400,{code:'WORKER_AI_INPUT_INVALID'});
    input=parsed;
  } catch { return json(400,{code:'WORKER_AI_INPUT_INVALID'}); }
  // A failed Auth transport is not malformed user input or proof of an expired session.
  try {
    const localAccount=await verifyAccessToken(url,authorization,req.signal);
    const authenticated=localAccount?{ok:true,status:200,data:{id:localAccount}}:await boundedJson(url+'/auth/v1/user',{headers:{apikey:anon,Authorization:authorization}},65536,5000,req.signal);
    if (!authenticated.ok && (authenticated.status===401 || authenticated.status===403)) return json(401,{code:'AUTH_REQUIRED'});
    if (!authenticated.ok || !id(authenticated.data?.id)) return json(503,{code:'AUTH_UNAVAILABLE'});
    account=authenticated.data.id;
  } catch { return json(503,{code:'AUTH_UNAVAILABLE'}); }
  const requestRpc=(name:string,args:Record<string,unknown>,signal:AbortSignal=req.signal,timeout=8000)=>
    // The SQL snapshot has its own 512 KiB bound; read/dispatch add an envelope.
    boundedJson(url+'/rest/v1/rpc/'+name,{method:'POST',headers:supabaseServiceHeaders(service,{'Content-Type':'application/json'}),body:JSON.stringify(args)},
      524288,timeout,signal);
  const rpc=async(name:string,args:Record<string,unknown>,signal=req.signal,timeout=8000)=> {
    const result=await requestRpc(name,args,signal,timeout);
    if (!result.ok) throw new Error('WORKER_AI_RPC_FAILED'); return result.data;
  };
  const identity={p_account_id:account,p_conversation_id:input.conversationId,p_client_request_id:input.clientRequestId};
  let ownedAttempt: string | null = null, retirementStarted = false;
  let research: ReturnType<typeof createResearchDeadline> | null = null;
  const fail=async()=>{
    research?.dispose();
    if(!ownedAttempt||retirementStarted)return;
    retirementStarted=true;
    // SQL locks this exact turn and cannot overwrite success or clear dispatch.
    // Cleanup must not inherit a disconnected client's aborted signal.
    try { await rpc('rpc_fail_worker_ai_turn_service',{...identity,p_attempt_id:ownedAttempt},new AbortController().signal,5000); }
    catch { /* The existing durable sweep handles a lost cleanup acknowledgement. */ }
  };
  const oneCall=Deno.env.get('AI_PROVIDER')==='gemini' && !!key && aiProviderRuntimeEnabled((name:string)=>Deno.env.get(name));
  let started: Record<string,any>|null=null;
  let claim: Record<string,any>, context:Record<string,any>;
  let ownedAreas: ReturnType<typeof decodeWorkerAreas> = null;
  // The public catalog has no user input or billing effect: read it while the turn is claimed instead of after.
  const catalogRead = isLiveTaxonomyIntake() ? measureAiPhase('WORKER_FULL_CATALOG', () => loadFullCatalogTree(
    (name: string, args: Record<string, unknown>, sig?: AbortSignal, t?: number) => rpc(name, args, sig ?? req.signal, t ?? 2500),
    req.signal)).catch(() => null) : null;
  try {
    // Owner, 16.12.2026: claim, budget reservation and dispatch in ONE database call.
    let value=await rpc(oneCall?'rpc_start_worker_ai_turn_service':'rpc_claim_worker_ai_turn_service',
      {...identity,p_text:input.text,...(oneCall?{p_max_cost_microusd:AI_TEST_LIMITS.llmReservationMicrousd}:{})});
    if(oneCall){started=object(value);value=started?.claimed;}
    if (!object(value) || typeof value.acquired!=='boolean' || !object(value.turn) || !id(value.turn.turnId) || !id(value.turn.attemptId)
      || value.turn.conversationId!==input.conversationId || value.turn.clientRequestId!==input.clientRequestId) throw new Error('WORKER_AI_INVALID');
    claim=value;
    if (!claim.acquired) return json(200,claim.turn);
    ownedAttempt=claim.turn.attemptId;
    // The locked claim includes the user message and context in the same
    // transaction. Older SQL snapshots still require their original reader.
    context=Object.hasOwn(claim,'context') ? claim.context
      : await rpc('rpc_read_worker_ai_context_service',{p_account_id:account,p_conversation_id:input.conversationId});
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
  } catch { await fail(); return json(409,{code:'WORKER_AI_NOT_CONFIRMED'}); }
  // Configuration and reservations precede provider I/O. Failed admission is a
  // known failure; later settlement keeps dispatch and request identity intact.
  if (Deno.env.get('AI_PROVIDER')!=='gemini' || !key || !aiProviderRuntimeEnabled((name:string)=>Deno.env.get(name))) {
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
  if (singlePassActive) {
    pendingWorkerClarificationHint = getUnconsumedClarificationHint(input.conversationId, context.revision);
    fullCatalog = await catalogRead;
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
  {
  const history=context.messages.slice(-30).map((row:any)=>({role:row.role==='ASSISTANT'?'model':'user',parts:[{text:String(row.body).slice(0,4000)}]}));
  // Keep a stable instruction prefix; current owned data always follows it.
  const stableParts=[{text:instruction()}];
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
    ...(needsWorkerTree ? [{text:singlePassTaxonomyInstruction(fullCatalog,'WORKER_CAPABILITY')}] : [])];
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
    responseSchema.required=[...(responseSchema.required ?? []),'serviceModeChanges'];
  // Stable public instructions/catalog use provider implicit caching. Private
  // history and current facts stay in contents; no cache-management HTTP or storage.

  body = JSON.stringify({
        systemInstruction: { parts: stableSystemParts },
        contents: augmentedHistory,
        generationConfig: {
          ...interviewGenerationConfig('MINIMAL'),
          maxOutputTokens: AI_TEST_LIMITS.llmMaxOutputTokens,
          responseMimeType: 'application/json',
          responseSchema: interviewSchemaDescriptions(responseSchema, 'WORKER_CAPABILITY'),
        },
      });
  }
  recordPromptShape('WORKER', body);
  if (new TextEncoder().encode(body).byteLength>AI_TEST_LIMITS.llmRequestBytes) { try { await fail(); } catch {} return json(413,{code:'WORKER_AI_CONTEXT_TOO_LARGE'}); }
  if (started) {
    // The one database call already reserved the budget and recorded dispatch (a refused budget already retired the attempt).
    if (started.budget?.admitted!==true || started.budget?.replay===true) { research.dispose(); return json(503,{code:String(started.budget?.code??'WORKER_AI_BUDGET_UNAVAILABLE')}); }
    const dispatched=object(started.dispatched), t=object(dispatched?.turn);
    if (!dispatched||typeof dispatched.dispatched!=='boolean'||!t||t.turnId!==claim.turn.turnId||t.attemptId!==claim.turn.attemptId) { await fail(); return json(409,{code:'WORKER_AI_NOT_CONFIRMED'}); }
    if (!dispatched.dispatched) { research.dispose(); return json(200,t); }
    commitDispatch();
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
      let previewed=false;
      const analyzeOutput = (raw: string) => {
        let output:Record<string,any>;
        let serviceModeChangesJson: unknown;
        let providerCapacityChangesJson: unknown;
        let taxonomyDecisions: any[] = [];
        let intentDecision: ReturnType<typeof takeConversationIntent>;
        let intentAllowsChanges=false, biographyAuthorized=false;
        let outputStage: 'JSON'|'INTENT'|'OUTPUT'|'SERVICES' = 'JSON';
        try {
          const providerOutput = JSON.parse(raw);
          outputStage='INTENT';
          intentDecision=takeConversationIntent(providerOutput);
          const guarded=guardInterviewIntentOutput(intentDecision.output,'WORKER');
          const extracted = needsWorkerTree ? takeSinglePassTaxonomy(guarded,fullCatalog) : {output:guarded,decisions:[]};
          taxonomyDecisions = extracted.decisions;
          const {serviceChanges,providerCapacityChanges,providerCapacityChangesJson:legacyCapacity,...parsed} = extracted.output;
          if (Object.hasOwn(extracted.output,'providerCapacityChanges') && Object.hasOwn(extracted.output,'providerCapacityChangesJson'))
            throw new Error('WORKER_AI_OUTPUT_INVALID');
          if (Object.hasOwn(extracted.output,'providerCapacityChanges') && !Array.isArray(providerCapacityChanges)
            || Object.hasOwn(extracted.output,'providerCapacityChangesJson') && typeof legacyCapacity!=='string')
            throw new Error('WORKER_AI_OUTPUT_INVALID');
          // One logical field: current structured arrays and the unambiguous
          // legacy JSON-string shape both reach the same declaration binder.
          providerCapacityChangesJson=Object.hasOwn(extracted.output,'providerCapacityChanges') ? providerCapacityChanges : legacyCapacity;
          let classified = parsed;
          if (serviceModeContext && object(parsed)) {
            const {serviceModeChanges,serviceModeChangesJson:legacyModes,...remaining}=parsed;
            if (Object.hasOwn(parsed,'serviceModeChanges') && Object.hasOwn(parsed,'serviceModeChangesJson'))
              throw new Error('WORKER_AI_OUTPUT_INVALID');
            if (Object.hasOwn(parsed,'serviceModeChanges') && !Array.isArray(serviceModeChanges)
              || Object.hasOwn(parsed,'serviceModeChangesJson') && typeof legacyModes!=='string')
              throw new Error('WORKER_AI_OUTPUT_INVALID');
            serviceModeChangesJson=Object.hasOwn(parsed,'serviceModeChanges') ? serviceModeChanges : legacyModes;
            classified=remaining;
          }
          outputStage='OUTPUT';
          output=parseWorkerOutput(classified);
          // guardInterviewIntentOutput freezes writes on REVIEW/BLOCK; the reply stays Gemini's own.
          intentAllowsChanges=['ALLOW','CLARIFY'].includes(output.safety);
          if(intentAllowsChanges) {
            outputStage='SERVICES';
            const servicePlan=serviceChanges;
            const bio=guardWorkerBiographyOutput(output,intentDecision,context.candidate.bio);
            output=bio.output;
            biographyAuthorized=bio.authorized;
            const services=applyWorkerServiceChanges(output,servicePlan,context.candidate,input.text,intentDecision);
            output=services.output;
            // A rejected service operation preserves the previous owned list.
            // Modes/classification for that effective list are admitted
            // independently below; rejected new services cannot enter it.
            // Availability is retired; no legacy calendar mutations or follow-up questions.
            // The area resolver validates its own field below, so an invalid
            // area cannot erase another independently admitted profile edit.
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
        return {output,serviceModeChangesJson,providerCapacityChangesJson,taxonomyDecisions,intentDecision,intentAllowsChanges,biographyAuthorized};
      };

      try {
        send('accepted');
        // Safety/action fields precede natural prose in new requests. The
        // provider reader withholds previews for old/unsafe headers.
        const recordFirstText=createAiFirstTextRecorder('WORKER',startedAt);
        const raw=await measureAiPhase('PROVIDER', () => streamGeminiTask({url:`https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:streamGenerateContent?alt=sse`,
          key,body,signal:research!.signal,purpose:'WORKER',onText:recordFirstText,
          onPreview:text=>{previewed=true;send('text_delta',{text});},
          onUsage:value=>{usage.value=value;},
          onUsageDetails:details=>recordGeminiUsage('WORKER',model,'SSE',details),timeoutMs:30000}));
        const {output: preparedOutput,serviceModeChangesJson,providerCapacityChangesJson,taxonomyDecisions,intentAllowsChanges,biographyAuthorized} = analyzeOutput(raw);
        let output = preparedOutput;
        let areaCheckFailed = false;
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
              // Gemini gets the lookup result and writes the reply before the person sees it (only on this failure).
              // An outage, or a failed extra call, keeps the plain sentence built from the same result.
              const informed=code!=='WORKER_AREA_UNAVAILABLE'
                ? await measureAiPhase('WORKER_AREA_REPLY',()=>areaResultReply({apiKey:key,model,supabaseUrl:url,serviceRoleKey:service,
                  accountId:account,clientRequestId:input.clientRequestId,history:context.messages,userText:input.text,code,place,
                  signal:completionSignal,recordUsage:(operationId,u)=>{void runInBackground(rpc('rpc_ai_test_record_usage_service',
                    {p_operation_id:operationId,p_model:model,p_prompt_tokens:u.promptTokens,p_output_tokens:u.outputTokens,
                      p_total_tokens:u.totalTokens},new AbortController().signal,3000).catch(()=>{}));}}))
                : null;
              output={...output,safety:'CLARIFY',patch:biographyAuthorized ? independent : areaIndependent,
                assistantMessage:informed??workerAreaFailureReply(code,place)};
            }
          }
        }
        let builtTaxonomy: any = null;
        if (singlePassActive && intentAllowsChanges && ['ALLOW','CLARIFY'].includes(output.safety)) {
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
        const unboundServices = new Set<string>();
        const taxonomyPlan = singlePassCapturePlan(builtTaxonomy, fullCatalog, (code: string) => { catalogCaptureIssue = code; },
          (service: string) => { unboundServices.add(service); });
        // Capacity admission is local and independent of area/mode reply wording.
        // Capacity is admitted against the effective owned skills. A rejected
        // service edit cannot erase a separate current-user declaration for a
        // service that was already offered; the binder and SQL check its exact
        // service identity, evidence and revision independently.
        const capacity=providerCapacityActive&&providerCapacityContext&&intentAllowsChanges
          && ['ALLOW','CLARIFY'].includes(output.safety)
          ? bindWorkerProviderCapacityProposals(providerCapacityChangesJson,{messages:context.messages},output.patch.skills??context.candidate.skills,providerCapacityContext)
          : null;
        // Only actual failures need local wording. Resolve them together so
        // one failed field never discards another valid change or clarification.
        const invalidModeRequest=builtTaxonomy?.failures?.some((failure: any) => failure.code === 'WORKER_MODE_REQUEST_INVALID');
        if (invalidModeRequest || capacity?.valid===false) {
          const {bio: _unconfirmedBio, ...independent}=output.patch;
          // Owner, 17.12.2026: Gemini's own reply stays; the server adds one plain question about the services it could not take.
          const messages = [output.assistantMessage];
          if (invalidModeRequest) {
            const unclear=[...new Set((builtTaxonomy?.failures??[]).filter((f: any)=>f.code==='WORKER_MODE_REQUEST_INVALID'&&typeof f.service==='string').map((f: any)=>f.service))];
            const named=unclear.length?unclear.map(s=>`„${s}“`).join(', '):'ovu uslugu';
            messages.push(`Za ${named} mi još treba jasan način rada: da li dolazite kod naručioca ili radite kod sebe, i kako predajete posao (onlajn, lično ili poštom)?`);
          }
          if (capacity?.valid===false) messages.push(workerProviderCapacityFailureMessage(capacity.invalidServices));
          output={...output,patch:biographyAuthorized ? output.patch : independent,
            safety:'CLARIFY',assistantMessage:messages.join(' ')};
        }
        if (builtTaxonomy?.proposals?.length && !taxonomyPlan) console.info('WORKER_TAXONOMY_HINT_CAPTURE', 'PAYLOAD_UNAVAILABLE',
          catalogCaptureIssue ?? 'NO_CODE', JSON.stringify(builtTaxonomy.proposals.map((p: any) => [p.action, p.mode, !!p.handoff, p.categoryId ? 'id' : '-'])),
          builtTaxonomy.catalogVersion === fullCatalog?.catalogVersion ? 'SAME_CATALOG' : 'CATALOG_MOVED', Array.isArray(builtTaxonomy.expectedItems) ? 'ITEMS' : 'NO_ITEMS');
        const completionRpc=taxonomyPlan ? 'rpc_complete_worker_ai_turn_with_first_plan_service' : 'rpc_complete_worker_ai_turn_service';
        let completionOutput=capacity ? {...output,providerCapacityChanges:capacity.changes} : output;
        if(catalogCaptureIssue==='EXISTING_CATALOG_LABEL_REQUIRES_ID'&&intentAllowsChanges
          &&['ALLOW','CLARIFY'].includes(completionOutput.safety)){
          const independentReply=areaCheckFailed || invalidModeRequest || capacity?.valid===false
            ? completionOutput.assistantMessage : null;
          completionOutput={...completionOutput,safety:'CLARIFY',
            assistantMessage:catalogCaptureFailureReply(independentReply)};
        }
        // Owner, 17.12.2026: a service the catalog could not take stays out of the review; the reply says so in plain words
        // instead of calling the profile ready, and the other services are kept.
        if(unboundServices.size&&intentAllowsChanges&&['ALLOW','CLARIFY'].includes(completionOutput.safety)){
          const names=[...unboundServices].map(name=>`„${name}“`).join(', ');
          completionOutput={...completionOutput,safety:'CLARIFY',assistantMessage:`${completionOutput.assistantMessage}\n\n`
            +`${unboundServices.size===1?'Uslugu':'Usluge'} ${names} još ne mogu da povežem sa odgovarajućim zadacima. Opišite ukratko šta tačno radite i kako predajete posao, pa ću ${unboundServices.size===1?'je':'ih'} dodati.`};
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
        if (turn.state === 'SUCCEEDED' && intentAllowsChanges && pendingWorkerClarificationHint?.service
          && builtTaxonomy?.proposals?.some((proposal: any) => proposal.service===pendingWorkerClarificationHint.service)) {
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
          // Authoritative history takes over the same live row after final;
          // an early answer is never appended twice, even if admission corrected it.
          if(!previewed)send('text_delta',{text:completionOutput.assistantMessage});
          send('final',{turn});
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
