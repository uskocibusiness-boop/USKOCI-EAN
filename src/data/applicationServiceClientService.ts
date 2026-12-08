import { decodeServiceHandoff, type ServiceHandoff } from '../contracts/serviceHandoff';
import { sesijaSada } from '../store/sesija';
import { decodeWorkerAiReview, workerAiClientService, type WorkerAiReview } from './workerAiClientService';
import { failure, readOwnedResult, record, sameId, timestamp, uuid, type ReceiptAccount } from './serverReceipt';
import { supabaseKlijent } from './supabaseClient';
import { applicationServiceOfferV2Built } from './applicationServiceOfferGate';

export type ApplicationServiceIntent = Readonly<ReceiptAccount & {
  applicationId: string; applicationVersion: number; needId: string; profileId: string;
}>;
export type ApplicationServiceMode = 'ON_SITE'|'REMOTE';
export type ApplicationServiceCapacity = 'PRIVATE'|'BUSINESS';
export type ApplicationServiceIdentity = Readonly<{categoryId:string;service:string}>;
export function sameApplicationServiceIdentity(expected:ApplicationServiceIdentity,actual:ApplicationServiceIdentity):boolean {
  return sameId(actual.categoryId,expected.categoryId)&&actual.service===expected.service;
}
export type ApplicationServiceDeclaration = Readonly<{capacity:ApplicationServiceCapacity;previousRevision:number}>;
export type ApplicationServiceOfferFacts = Readonly<{service:string;categoryId:string;modes:readonly ApplicationServiceMode[];providerCapacity:ApplicationServiceCapacity|null;capacityRevision:number}>;
/** Canonical order and exact membership; never infer a mode from the application. */
export function applicationServiceModes(value:unknown): ApplicationServiceMode[]|null {
  if (!Array.isArray(value)||value.length<1||value.length>2||value.some(x=>x!=='ON_SITE'&&x!=='REMOTE')||new Set(value).size!==value.length) return null;
  return (['ON_SITE','REMOTE'] as const).filter(mode=>value.includes(mode));
}
export type ApplicationServiceReview = Readonly<{
  state: 'READY' | 'EXPIRED' | 'SAVED' | 'CONFIRMED' | 'CHANGED';
  service: string; mode: 'REMOTE' | 'ON_SITE'; categoryId: string;
  handoff: ServiceHandoff | null; review: WorkerAiReview; selectedModes?:readonly ApplicationServiceMode[]; declaration?:ApplicationServiceDeclaration;
}>;
export type ApplicationServiceResult = { state: 'NONE'; offer?:ApplicationServiceOfferFacts } | ApplicationServiceReview;

const errors: Readonly<Record<string, string>> = {
  AUTH_ACCOUNT_CHANGED: 'Nalog je promenjen. Ponovo otvorite prijavu.',
  APPLICATION_SERVICE_DENIED: 'Dopuna profila nije dostupna za ovu prijavu.',
  APPLICATION_SERVICE_INPUT_INVALID: 'Ponovo otvorite poslatu prijavu.',
  APPLICATION_SERVICE_PROFILE_DRAFT_OPEN: 'Najpre dovršite započetu izmenu radnog profila.',
  APPLICATION_SERVICE_DRAFT_CHANGED: 'Radni profil je u međuvremenu izmenjen. Nastavite u radnom profilu.',
  APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED: 'Najpre dopunite postojeće usluge u radnom profilu.',
  APPLICATION_SERVICE_AREA_REQUIRED: 'Za rad na lokaciji najpre navedite područje rada u profilu.',
  APPLICATION_SERVICE_TASK_CHANGED: 'Podaci zadatka su promenjeni. Uslugu možete dodati kroz radni profil.',
  APPLICATION_SERVICE_MODE_REQUIRED: 'Izaberite način na koji nudite ovu uslugu.',
  APPLICATION_SERVICE_CAPACITY_REQUIRED: 'Izaberite u kom svojstvu pružate ovu uslugu.',
  PROVIDER_CAPACITY_STALE: 'Podaci o usluzi su promenjeni. Osvežite prikaz i potvrdite ponovo.',
  APPLICATION_SERVICE_ALREADY_PRESENT: 'Ova usluga i način rada već su u Vašem profilu.',
  APPLICATION_SERVICE_LIMIT: 'Dostignut je broj usluga u profilu. Pregledajte postojeće usluge.',
  WORKER_PROFILE_RESTRICTED: 'Dopuna trenutno nije dostupna. Proverite radni profil.',
};

function valid(input: ApplicationServiceIntent): boolean {
  return uuid(input.accountId) && Number.isSafeInteger(input.accountRevision)
    && uuid(input.applicationId) && Number.isSafeInteger(input.applicationVersion)
    && input.applicationVersion > 0 && input.applicationVersion <= 2147483647
    && uuid(input.needId) && uuid(input.profileId);
}
export function applicationServiceAccountCurrent(input: ApplicationServiceIntent): boolean {
  const owner = sesijaSada();
  return owner.user?.id === input.accountId && owner.accountRevision === input.accountRevision;
}
export function decodeApplicationServiceResult(raw: unknown, input: ApplicationServiceIntent): ApplicationServiceResult | null {
  const row = record(raw);
  if (!valid(input) || !row || row.applicationVersion !== input.applicationVersion
    || !sameId(row.accountId, input.accountId) || !sameId(row.applicationId, input.applicationId)
    || !sameId(row.needId, input.needId) || !sameId(row.profileId, input.profileId)) return null;
  const common = ['accountId', 'applicationId', 'applicationVersion', 'needId', 'profileId', 'state'];
  if (row.state === 'NONE') {
    if (Object.keys(row).length===common.length) return {state:'NONE'};
    const o=record(row.offer),modes=applicationServiceModes(o?.modes);
    if (Object.keys(row).length!==common.length+1||!o||Object.keys(o).length!==5
      ||typeof o.service!=='string'||!o.service.trim()||o.service.length>120||!uuid(o.categoryId)
      ||/[\u0000-\u001f\u007f]/.test(o.service)||!modes||(o.providerCapacity!==null&&o.providerCapacity!=='PRIVATE'&&o.providerCapacity!=='BUSINESS')
      ||typeof o.capacityRevision!=='number'||!Number.isInteger(o.capacityRevision)||o.capacityRevision<0||o.capacityRevision>2147483647) return null;
    return {state:'NONE',offer:{service:o.service,categoryId:o.categoryId,modes,providerCapacity:o.providerCapacity,capacityRevision:o.capacityRevision}};
  }
  const selectedModes=Object.hasOwn(row,'selectedModes')?applicationServiceModes(row.selectedModes):null;
  if(Object.hasOwn(row,'selectedModes')&&!selectedModes)return null;
  if (!['READY', 'EXPIRED', 'SAVED', 'CONFIRMED', 'CHANGED'].includes(row.state as string)
    || Object.keys(row).length !== common.length + 5 + (selectedModes?1:0)
    || !['service', 'mode', 'categoryId', 'handoff', 'review'].every(key => Object.hasOwn(row, key))
    || typeof row.service !== 'string' || !row.service.trim() || row.service.length > 500
    || /[\u0000-\u001f\u007f]/.test(row.service) || !uuid(row.categoryId)
    || (row.mode !== 'REMOTE' && row.mode !== 'ON_SITE')) return null;
  const nested = record(row.review);
  if (!nested || !uuid(nested.conversationId)) return null;
  const review = decodeWorkerAiReview(row.review, input.accountId, nested.conversationId);
  const handoff = row.handoff === null ? null : decodeServiceHandoff(row.handoff);
  if (!review || !sameId(review.profileId, input.profileId) || review.activate || !review.canAccept
    || review.classificationState !== 'READY' || (row.handoff !== null && (!handoff || row.mode !== 'REMOTE'))) return null;
  // New direct offers carry their origin in the server-digested review,
  // not in a classification reason. Historical V1 receipts remain readable.
  if(review.classificationCatalogSchema==='CATALOG_TREE_V2'){
    const source=review.applicationServiceSource;
    if(!source||!sameId(source.applicationId,input.applicationId)||source.applicationVersion!==input.applicationVersion
      ||!sameId(source.needId,input.needId)||!sameId(source.categoryId,row.categoryId)||source.service!==row.service
      ||!selectedModes||JSON.stringify(applicationServiceModes(source.selectedModes))!==JSON.stringify(selectedModes)
      ||!selectedModes.includes(row.mode))return null;
    const target=review.classificationCandidates?.find(p=>p.action==='REUSE_EXISTING'&&'schema' in p
      &&sameId(p.categoryId,source.categoryId)&&p.service===source.service&&p.mode===row.mode);
    if(!target||JSON.stringify(target.handoff??null)!==JSON.stringify(handoff))return null;
    return {state:row.state as ApplicationServiceReview['state'],service:row.service,mode:row.mode,categoryId:row.categoryId,handoff,review,selectedModes,
      declaration:{capacity:source.capacity,previousRevision:source.previousRevision}};
  }
  // A legacy marker identifies only a historical V1 receipt.
  const plans = review.classificationCandidates?.filter(plan => 'reason' in plan && plan.reason === `APPLICATION_SERVICE:${input.applicationId.toLowerCase()}:${input.applicationVersion}`);
  const categoryId=row.categoryId;
  const modes=selectedModes??[row.mode];
  const target=plans?.find(plan=>plan.mode===row.mode);
  if(!target||!plans||plans.length!==modes.length||new Set(plans.map(p=>p.mode)).size!==modes.length
    ||plans.some(p=>p.action!=='REUSE_EXISTING'||!sameId(p.categoryId,categoryId)||p.service!==row.service||!modes.includes(p.mode))
    ||JSON.stringify(target.handoff??null)!==JSON.stringify(handoff)) return null;
  // New optional-card receipts must use the exact canonical tree label in every selected mode.
  if(selectedModes&&plans.some(p=>p.action!=='REUSE_EXISTING'||!('categoryLabel' in p)||p.categoryLabel!==row.service))return null;
  const capacity=review.reviewedProviderCapacities?.find(c=>c.service===row.service&&sameId(c.categoryId,categoryId));
  if(selectedModes&&(!capacity||!['PRIVATE','BUSINESS'].includes(capacity.capacity)||!Number.isInteger(capacity.previousRevision)||capacity.previousRevision<0))return null;
  const declaration=capacity&&(capacity.capacity==='PRIVATE'||capacity.capacity==='BUSINESS') ? {capacity:capacity.capacity,previousRevision:capacity.previousRevision} : undefined;
  return { state: row.state as ApplicationServiceReview['state'], service: row.service, mode: row.mode,
    categoryId: row.categoryId, handoff, review, ...(selectedModes?{selectedModes,declaration}: {}) };
}

export const applicationServiceClientService = {
  /** prepare=false is strictly read-only, including after an uncertain Save. */
  async read(input: ApplicationServiceIntent, prepare = false, modes?:readonly ApplicationServiceMode[], declaration?:ApplicationServiceDeclaration, identity?:ApplicationServiceIdentity) {
    // Keep the dispatched offer identity and declaration stable until readback.
    input = { ...input };
    declaration = declaration ? { ...declaration } : undefined;
    identity = identity ? { ...identity } : undefined;
    if (!valid(input)) return failure('APPLICATION_SERVICE_INPUT_INVALID', errors.APPLICATION_SERVICE_INPUT_INVALID);
    // WI-23 A: the server has only the 5-argument signature; no read or prepare is sent while the flag is off.
    if (!applicationServiceOfferV2Built()) return failure('APPLICATION_SERVICE_OFFER_UNAVAILABLE', 'Usluga nije dodata. Možete je dodati u JA MOGU.');
    const selected=prepare?applicationServiceModes(modes):[];
    if(!selected)return failure('APPLICATION_SERVICE_MODE_REQUIRED',errors.APPLICATION_SERVICE_MODE_REQUIRED);
    if(prepare&&(!declaration||!['PRIVATE','BUSINESS'].includes(declaration.capacity)||!Number.isInteger(declaration.previousRevision)||declaration.previousRevision<0||declaration.previousRevision>2147483647))return failure('APPLICATION_SERVICE_CAPACITY_REQUIRED','Izaberite u kom svojstvu pružate ovu uslugu.');
    if(prepare&&(!identity||!uuid(identity.categoryId)||typeof identity.service!=='string'||!identity.service.trim()
      ||identity.service.length>120||/[\u0000-\u001f\u007f]/.test(identity.service)))return failure('APPLICATION_SERVICE_TASK_CHANGED',errors.APPLICATION_SERVICE_TASK_CHANGED);
    const result = await readOwnedResult<ApplicationServiceResult>({ account: input, errors, write: prepare,
      fallback: 'APPLICATION_SERVICE_UNCONFIRMED', invalid: 'APPLICATION_SERVICE_INVALID_RECEIPT',
      request: signal => supabaseKlijent().rpc('rpc_worker_service_from_application', {
        p_expected_user_id: input.accountId, p_application_id: input.applicationId,
        p_worker_profile_id: input.profileId, p_expected_application_version: input.applicationVersion, p_prepare: prepare, p_execution_modes:selected,
        p_provider_capacity:prepare?declaration!.capacity:null,p_expected_capacity_revision:prepare?declaration!.previousRevision:null,
        p_expected_category_id:prepare?identity!.categoryId:null,p_expected_service_label:prepare?identity!.service:null,
      }).abortSignal(signal),
      decode(raw) {
        const result=decodeApplicationServiceResult(raw,input);
        if(!result)return null;
        if(result.state==='NONE')return !prepare&&result.offer?result:null;
        if(!result.selectedModes||prepare&&(result.review.classificationCatalogSchema!=='CATALOG_TREE_V2'||JSON.stringify(result.selectedModes)!==JSON.stringify(selected)||result.declaration?.capacity!==declaration?.capacity||result.declaration?.previousRevision!==declaration?.previousRevision||!identity||!sameApplicationServiceIdentity(identity,result)))return null;
        return result;
      },
    });
    // Historical receipts are still readable, but an unfinished legacy review
    // must not become a new writable offer after the V2 cutover. Send the user
    // to the existing profile path instead of repeatedly preparing V1.
    if(result.ok&&result.podatak.state!=='NONE'
      &&result.podatak.review.classificationCatalogSchema!=='CATALOG_TREE_V2'
      &&(result.podatak.state==='READY'||result.podatak.state==='EXPIRED'))
      return failure('APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED',errors.APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED);
    return result;
  },
  async save(input: ApplicationServiceIntent, value: ApplicationServiceReview) {
    if (!valid(input) || !applicationServiceAccountCurrent(input)) return failure('AUTH_ACCOUNT_CHANGED', errors.AUTH_ACCOUNT_CHANGED);
    // Read, prepare and Save share the same readiness boundary. A stale receipt
    // must not reopen the retired direct offer while only the JA MOGU path is enabled.
    if (!applicationServiceOfferV2Built()) return failure('APPLICATION_SERVICE_OFFER_UNAVAILABLE', 'Usluga nije dodata. Možete je dodati u JA MOGU.');
    if (value.state !== 'READY' || !sameId(value.review.accountId, input.accountId)
      || !sameId(value.review.profileId, input.profileId) || !timestamp(value.review.expiresAt)
      || Date.parse(value.review.expiresAt) <= Date.now()
      || value.review.classificationCatalogSchema!=='CATALOG_TREE_V2') {
      return failure('APPLICATION_SERVICE_EXPIRED', 'Usluga nije dodata. Pokušajte ponovo.');
    }
    // Reuse the same owned receipt validation as Prepare/readback. The
    // displayed mode/handoff and signed projection must still agree at Save.
    const checked=decodeApplicationServiceResult({
      accountId:input.accountId,applicationId:input.applicationId,applicationVersion:input.applicationVersion,
      needId:input.needId,profileId:input.profileId,state:value.state,service:value.service,
      mode:value.mode,categoryId:value.categoryId,handoff:value.handoff,review:value.review,selectedModes:value.selectedModes,
    },input);
    if(!checked||checked.state!=='READY'||!checked.declaration
      ||checked.declaration.capacity!==value.declaration?.capacity
      ||checked.declaration.previousRevision!==value.declaration?.previousRevision) {
      return failure('APPLICATION_SERVICE_EXPIRED', 'Usluga nije dodata. Pokušajte ponovo.');
    }
    // Existing signed Save/outbox/binder, with one stable key after an app restart.
    // No client category write, model call, activation or automatic retry.
    return workerAiClientService.save(value.review, input.applicationId);
  },
};
