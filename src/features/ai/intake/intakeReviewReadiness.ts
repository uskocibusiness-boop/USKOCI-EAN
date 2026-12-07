import type { AiNeedV2Conversation } from '../../../contracts/aiNeedV2';
import type { AiTaskReviewEnvelope } from '../../../data/aiTaskReviewClientService';
import type { WorkerAiSnapshot } from '../../../data/workerAiClientService';
import { WORKER_PROVIDER_CAPACITY_POLICY } from '../../../contracts/workerProviderCapacityReview';
import { reviewFactProblem } from '../../../data/reviewFactProblem';
import { normalizeNeedLocation, pointsMissing, needExecutionScopes } from '../../../lib/location';
import { completeDraftProposal } from '../../../ui/v2/draftSummary';

// In-memory comparison only. Neither conversation values nor this key belong in
// logs/storage. Object member order from separate JSON responses is irrelevant.
const ordered = (value: unknown): unknown => Array.isArray(value) ? value.map(ordered)
  : value !== null && typeof value === 'object'
    ? Object.fromEntries(Object.entries(value).sort(([a], [b]) => a.localeCompare(b)).map(([key, item]) => [key, ordered(item)]))
    : value;
const factKey = (facts: readonly { key: string; value: unknown; status: string; id: string | null }[]) => JSON.stringify(
  facts.filter(fact => fact.status !== 'UNKNOWN').map(({ key, value, status, id }) => ({ key, value: ordered(value), status, id }))
    .sort((a, b) => a.key.localeCompare(b.key)));

export function taskReadinessKey(conversation: AiNeedV2Conversation): string {
  return JSON.stringify([conversation.conversationId, conversation.status, conversation.safety,
    conversation.messages.map(message => message.id), factKey(conversation.facts)]);
}

function taskLocation(conversation: AiNeedV2Conversation) {
  const fact = (key: string) => conversation.facts.find(item => item.key === key && item.status !== 'UNKNOWN')?.value ?? null;
  return normalizeNeedLocation({ taskCountryCode: fact('need.task_country_code'), geography: fact('need.task_geography'),
    exactAddress: fact('need.exact_address'), accessNotes: fact('need.access_notes'), resolvedLocation: fact('need.resolved_location') });
}

export function taskReadyToPrepare(conversation: AiNeedV2Conversation): boolean {
  if (conversation.status !== 'OPEN' || conversation.safety !== 'ALLOW' || !completeDraftProposal(conversation.facts)) return false;
  const location = taskLocation(conversation);
  if (!location) return false;
  const points = pointsMissing(location.geography, location.resolvedLocation);
  return location.geography.mode === 'REMOTE' || points.total > 0 && points.done === points.total;
}

export function taskReviewReady(review: AiTaskReviewEnvelope | null | undefined, conversation: AiNeedV2Conversation, now = Date.now()): boolean {
  const location = taskLocation(conversation);
  // The signed server review omits handoff when no REMOTE option is accepted. Compare that
  // same projection after a mode correction, without changing conversation facts
  // or accepting an extra handoff in the signed on-site review.
  const facts = location && !needExecutionScopes(location.geography).includes('REMOTE')
    ? conversation.facts.filter(fact => fact.key !== 'need.handoff') : conversation.facts;
  return !!review && taskReadyToPrepare(conversation) && review.conversationId === conversation.conversationId
    && review.canAccept && review.safety === 'ALLOW' && review.classificationState === 'READY'
    && review.missingRequired.length === 0 && Date.parse(review.expiresAt) > now
    && factKey([...review.publicProjection, ...review.ownerPrivateProjection]) === factKey(facts)
    && JSON.stringify(ordered(normalizeNeedLocation(review.location))) === JSON.stringify(ordered(location))
    && !reviewFactProblem(review, now)
    && !review.publicProjection.some(fact => fact.key === 'need.verified_identity_required' && fact.value === true);
}

// An already opened review may stay visible after expiry, with Save disabled.
// This check is never sufficient to admit a new review or a Save command.
export function workerReviewPresentable(snapshot: WorkerAiSnapshot): boolean {
  const review = snapshot.review;
  if (!review || snapshot.status !== 'OPEN' || snapshot.stale || snapshot.safety !== 'ALLOW'
    || review.accountId !== snapshot.accountId || review.conversationId !== snapshot.conversationId
    || review.profileId !== snapshot.profileId || review.revision !== snapshot.revision
    || JSON.stringify(ordered(review.profile)) !== JSON.stringify(ordered(snapshot.candidate))
    || !review.canAccept || review.missingRequired.length || review.classificationState !== 'READY'
    || review.providerCapacityPolicy!==WORKER_PROVIDER_CAPACITY_POLICY
    || !review.profile.skills.length || review.reviewedProviderCapacities?.length!==review.profile.skills.length
    || review.reviewedProviderCapacities.some(item=>item.capacity!=='PRIVATE'&&item.capacity!=='BUSINESS')) return false;
  const onSite = review.reviewedServiceModes?.some(item => item.mode === 'ON_SITE');
  return !onSite || !!review.profile.workAreas?.length
    || !!review.profile.location.operatingCountryCode && review.profile.location.city.trim().length >= 2;
}

export function workerReviewReady(snapshot: WorkerAiSnapshot, now = Date.now()): boolean {
  return workerReviewPresentable(snapshot) && Date.parse(snapshot.review!.expiresAt) > now;
}

// Same rule as supabase/functions/_shared/singlePassTaxonomy.mjs humanServiceLabel:
// a catalog UUID, dotted/snake_case key or code is never the owner's service name.
const TECHNICAL_ID = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
export function humanServiceLabel(value: unknown): string | null {
  if (typeof value !== 'string') return null;
  const label = value.trim();
  if (label.length < 3 || label.length > 120 || /[<>{}[\]\\\u0000-\u001f]/u.test(label)) return null;
  if (TECHNICAL_ID.test(label) || !/\p{L}{2}/u.test(label)) return null;
  if (/^[\p{L}\d]+(?:[_.:/#][\p{L}\d]+)+$/u.test(label)) return null;
  if (/^[A-Z\d_-]+$/u.test(label) && /[\d_]/u.test(label)) return null;
  return label;
}

// The one concrete chat question for a ready NEED interview whose service is not
// yet bound by the server. Identical wording to the interview's own question.
export function serviceConfirmationQuestion(service: unknown): string {
  const label = humanServiceLabel(service);
  return label
    ? `Da li je „${label}“ tačan opis posla koji Vam treba? Ako nije, opišite posao svojim rečima.`
    : 'Kako biste jednom rečenicom opisali posao koji Vam treba?';
}

// NEED only: why a prepared review could not open as the review card. A ready
// interview never ends silently. A pending classification alone is not evidence
// that the person must repeat a known service description.
export function taskReviewPreparationMessage(review: Pick<AiTaskReviewEnvelope, 'classificationState' | 'missingRequired'>,
  conversation: AiNeedV2Conversation): string {
  const state = review.classificationState;
  if (state === undefined || state === 'PENDING_CLASSIFICATION') {
    const category = conversation.facts.find(fact => fact.key === 'need.category' && fact.status !== 'UNKNOWN')?.value;
    return humanServiceLabel(category)
      ? 'Povezivanje usluge još nije potvrđeno. Proverite stanje; nije potrebno da ponavljate opis.'
      : serviceConfirmationQuestion(category);
  }
  if (state === 'READY') return review.missingRequired.length
    ? 'Dopunite podatke koji nedostaju u razgovoru, pa će se pregled otvoriti.'
    : 'Podaci u razgovoru su se promenili posle pripreme pregleda. Proverite stanje da biste otvorili novi pregled.';
  return classificationPreparationMessage(state)
    ?? 'Potvrda pregleda trenutno nije dostupna. Podaci iz razgovora ostaju sačuvani; proverite stanje.';
}

// A technical failure never asks the person to restate an already understood job.
export function classificationPreparationMessage(state: string | undefined): string | null {
  if (state === 'READY') return null;
  if (state === 'SERVICE_MODE_CONFIRMATION_REQUIRED') return 'Način rada za uslugu još nije razjašnjen. Dopunite taj podatak u razgovoru.';
  if (state === 'CATALOG_UNAVAILABLE') return 'Provera usluge trenutno nije dostupna. Pokušajte ponovo kasnije; podaci iz razgovora ostaju sačuvani.';
  if (state === 'STALE_CATALOG') return 'Potvrda povezivanja usluge više nije važeća. Potrebna je nova provera; nije potrebno da ponavljate opis.';
  // REVIEW_REQUIRED does not prove that a human answer is missing. Only the
  // interview's concrete semantic question may request additional job details.
  if (state === 'REVIEW_REQUIRED') return 'Povezivanje usluge zahteva dodatnu proveru. Podaci su sačuvani; nije potrebno da birate kategoriju ili ponavljate opis.';
  return state === 'PENDING_CLASSIFICATION'
    ? 'Podaci su sačuvani u razgovoru. Povezivanje usluge još nije potvrđeno.'
    : 'Potvrda pregleda trenutno nije dostupna. Podaci iz razgovora ostaju sačuvani; proverite stanje.';
}
