// @ts-nocheck
import { createAiFirstTextRecorder, measureAiPhase, recordGeminiUsage } from '../_shared/aiPhaseTiming.mjs';
import { getOrCreateGeminiContextCache } from '../_shared/geminiContextCache.mjs';
import { readSupabasePublishableKey, readSupabaseServiceKey, supabaseServiceHeaders } from '../_shared/supabaseKeys.mjs';
import { aiProviderRuntimeEnabled, taxonomyIntakeEnabled } from '../_shared/taxonomyRuntimeConfig.mjs';
// New taxonomy operations have a single explicit server-side rollout owner.
import { AI_CREDITS_UNAVAILABLE, AI_DIAGNOSTICS_HEADER, AI_DIAGNOSTICS_VERSION, AI_AVAILABILITY_HEADER } from '../../../src/contracts/aiAvailability.ts';
import { AI_PROVISIONAL_STREAM_HEADER, AI_PROVISIONAL_STREAM_VERSION } from '../../../src/contracts/aiProvisionalStream.ts';
import { createProvisionalTextRelay, provisionalUserEvidence } from '../_shared/assistantMessageStream.ts';
// USKOCI server-side AI intake boundary.
// Provider secrets live only in Supabase Edge Function environment. Never expose
// GEMINI_API_KEY / SUPABASE_SERVICE_ROLE_KEY to Expo, source or logs.

import {
  LEGACY_FACT_SCHEMA_V1,
  NEED_FACT_SCHEMA_V2,
  NEED_FACT_V2_DEFINITIONS,
  AI_PROPOSABLE_NEED_FACT_V2_KEYS,
  MAX_AI_NEED_FACT_V2_PROPOSALS,
  NEED_FACT_TURN_CAPABILITY_HEADER,
  NEED_FACT_TURN_CAPABILITY_VERSION,
  isAiProposableNeedFactV2Key,
  isNeedFactV2Key,
} from '../../../src/contracts/needFactsV2.ts';
import { decodeTaskApplicationDeadlineFact } from '../../../src/contracts/taskApplicationDeadline.ts';
import { calendarInstant } from '../../../src/lib/calendarTime.ts';

import { validLocationContext, locationProviderSchema, locationInstruction, parseLocationOutput, validLocationEnvelope, type LocationContext, type LocationAction } from '../_shared/locationReply.ts';

import { interviewVoiceInstruction } from '../_shared/interviewVoiceInstruction.mjs';
import { staleExactAddressRealignment } from '../_shared/placeCorrection.mjs';
import { needConversationInstruction } from '../_shared/needConversationInstruction.mjs';
import { AI_TEST_LIMITS, reserveAiTestBudget } from '../_shared/aiTestBudget.ts';
import { GeminiCreditsUnavailableError, GeminiSafetyBlockedError, experimentalGeminiResponseSchema, geminiProviderWireBody, geminiRequestBody, decodeGeminiUsage, streamGeminiTask, type GeminiUsage } from '../_shared/geminiTaskStream.ts';
import { singlePassTaxonomyInstruction, withSinglePassTaxonomySchema, takeSinglePassTaxonomy, singlePassCapturePlan, singlePassCompletion, withUnresolvedSinglePassReply, humanServiceLabel, needClassificationReminder, needCatalogIdentity, needMixedPlanIdentity } from '../_shared/singlePassTaxonomy.mjs';
import { completeFirstPlan } from '../_shared/completeFirstPlan.ts';
import { preparedAiInputEnabled, readPreparedInput, readPreparedInputByIdentity, preparedRecoveryStatus, prepareAiInput, dispatchPreparedInput, type PreparedInput } from '../_shared/preparedAiInput.ts';
import { serviceExecutionInstruction } from '../_shared/serviceExecutionInstruction.mjs';
import { decodeServiceHandoff } from '../_shared/serviceHandoff.mjs';
import { confirmedSlots, mapCanOpen, placeSlots, placeStateForAi } from '../../../src/contracts/placeReadiness.ts';
import { createResearchDeadline } from '../_shared/researchDeadline.ts';
import { INTERVIEW_INTENT_HEADER, INTERVIEW_INTENT_CAPABILITY, withConversationIntentSchema,
  takeConversationIntent, intentAllowsDomain, guardInterviewIntentOutput, conversationIntentHint, clarificationQuestion } from '../_shared/conversationIntent.mjs';
import { needConversationIntentInstruction } from '../_shared/needConversationIntentInstruction.mjs';
import { scrubPublicTaskProposals } from '../_shared/publicTextPrivacy.mjs';

import {
  buildFullTreeTaxonomyProposals,
  loadFullCatalogTree,
  restorePreparedCatalog, preparedCatalogEnvelope,
  taskTaxonomyMode,
  taskClassificationFingerprint,
  runInBackground,
  persistClarificationHint,
  persistConsumeClarificationHint,
  fetchUnconsumedClarificationHint,
} from '../_shared/backgroundTaxonomyArchitect.mjs';

const isLiveTaxonomyIntake = (): boolean => taxonomyIntakeEnabled((key:string)=>Deno.env.get(key));

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': `authorization, apikey, content-type, x-client-info, ${NEED_FACT_TURN_CAPABILITY_HEADER}, ${INTERVIEW_INTENT_HEADER}, ${AI_PROVISIONAL_STREAM_HEADER}`,
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const LEGACY_FACT_KEYS = [
  'naslov', 'opis', 'kategorija', 'datum', 'vreme',
  'polaziste', 'odrediste', 'osoba', 'vozilo', 'uslovi',
] as const;
const legacyFactKeySet = new Set<string>(LEGACY_FACT_KEYS);
// Retired requirements stay readable in historical NEED_FACT_V2 documents, but
// a new interview may only propose conditions the current product enforces.
// Keep the old deployed writer compatible until the candidate registry/review RPC
// is admitted. A source build alone must not send an unknown fact to DEV.
const applicationDeadlineEnabled = () => Deno.env.get('USKOCI_TASK_AI_APPLICATION_DEADLINE_V1') === 'true';
export const INTERVIEW_NEED_FACT_V2_KEYS = AI_PROPOSABLE_NEED_FACT_V2_KEYS.filter(key => key !== 'need.required_licenses')
  .filter(key => key !== 'need.response_deadline' || applicationDeadlineEnabled());
const interviewFactKeySet = new Set<string>(INTERVIEW_NEED_FACT_V2_KEYS);
// Manual form witnesses remain in the full registry, but are neither AI input
// nor AI proposals. Keep legacy context during the existing schema transition.
const AI_CONTEXT_FACT_KEYS = [...LEGACY_FACT_KEYS, ...INTERVIEW_NEED_FACT_V2_KEYS];
const aiContextFactKeySet = new Set<string>(AI_CONTEXT_FACT_KEYS);
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const PRICE_MODES = new Set(['MY_PRICE', 'OFFERS']);
const PRICE_BASES = new Set(['TOTAL', 'PER_PERSON', 'HOURLY']);
const SCHEDULE_KINDS = new Set([
  'FIXED_WINDOW',
  'FLEXIBLE',
  'REMOTE_ANYTIME',
  'TODAY_FLEXIBLE',
  'TOMORROW_FLEXIBLE',
  'WEEK_FLEXIBLE',
]);
const GEOGRAPHY_MODES = new Set(['STATIONARY', 'POINT_TO_POINT', 'MULTI_STOP', 'AREA_BASED', 'REMOTE']);

type FactSchemaVersion = typeof LEGACY_FACT_SCHEMA_V1 | typeof NEED_FACT_SCHEMA_V2;
type ParsedTurn = {
  safety: 'ALLOW' | 'CLARIFY' | 'REVIEW' | 'BLOCK';
  assistantMessage: string;
  proposals: Array<Record<string, unknown>>;
  // Set only by the deterministic guard, never accepted from model output.
  priceRetraction?: 'UNSUPPORTED_CURRENCY' | 'AMBIGUOUS_CURRENCY' | 'UNSUPPORTED_PRICE_BASIS';
  locationAction?: LocationAction;
  // A rejected provider topology is never a new fact or permission to bind the old mode.
  geographyRejected?: boolean;
  dialogue?: { next: string; questionKey: string; taskRelation: string; priceUnit: string; schedulePattern: string; scheduleLimits?: string };
  // Validated current-turn provider proposal. Never part of a fact/SQL receipt.
  intentDecision?: ReturnType<typeof takeConversationIntent>;
  intentAllowsChanges?: boolean;
  // Set only by settleSchedule (server): this turn decides a new schedule, so bounds it does not set again are superseded.
  scheduleBoundsCleared?: boolean;
  // The normal guard path has already settled admitted schedule facts before evaluating readiness.
  scheduleSettled?: boolean;
  // Set only by guardConversationTurn: nothing required is missing and the server state of the map/review (AI-7) was known, so
  // the reply's claims about the next step were already checked against it.
  stepChecked?: boolean;
  // Set with stepChecked only while a point of the current place still waits on the map: the person's real next step,
  // true whatever the classification state. Never a classification or readiness claim.
  nextStep?: string;
};

const DIALOGUE_VALUES = {
  next: ['ASK', 'CLARIFY', 'REVIEW', 'ACK', 'ANSWER'],
  questionKey: ['', 'need.description', 'need.people_needed', 'need.price_mode', 'need.price_rsd', 'need.price_basis',
    'need.schedule_kind', 'need.starts_at', 'need.ends_at',
    ...(applicationDeadlineEnabled() ? ['need.response_deadline'] : []),
    'need.task_country_code', 'need.task_geography', 'need.handoff'],
  taskRelation: ['CONTINUE', 'DIFFERENT_TASK', 'UNCLEAR'],
  priceUnit: ['WHOLE_JOB', 'PER_DAY', 'PER_HOUR', 'PER_TEAM_HOUR', 'UNSPECIFIED'],
  schedulePattern: ['SINGLE', 'FLEXIBLE_RANGE', 'REPEATED', 'UNSPECIFIED'],
};
// AI-7 (owner, 06.12.2026): the model's reading of whether THIS message intentionally withdraws known time limits. A separate
// field (not in DIALOGUE_VALUES) so an output from an earlier prepared request without it stays valid and means KEEP.
const SCHEDULE_LIMITS = ['KEEP', 'REPLACE'];

type ServerTimeContext = {
  nowUtc: string;
  timeZone: 'Europe/Belgrade';
  localDate: string;
  localTime: string;
  utcOffset: string;
  nextCalendarWeek: { startsAt: string; endsAt: string; inclusiveLastDate: string } | null;
};

function serbiaTimeParts(now: Date): Omit<ServerTimeContext, 'nextCalendarWeek'> {
  const timeZone = 'Europe/Belgrade' as const;
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone, year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23',
    timeZoneName: 'longOffset',
  }).formatToParts(now);
  const part = (type: string) => parts.find((item) => item.type === type)?.value ?? '';
  return {
    nowUtc: now.toISOString(), timeZone,
    localDate: `${part('year')}-${part('month')}-${part('day')}`,
    localTime: `${part('hour')}:${part('minute')}:${part('second')}`,
    utcOffset: part('timeZoneName').replace(/^GMT/, '') || '+00:00',
  };
}

function serbiaMidnight(localDate: string): string | null {
  // Resolve a calendar date with the IANA rules for that date, never today's
  // offset. The round trip rejects a nonexistent midnight instead of shifting it.
  const wallTime = Date.parse(`${localDate}T00:00:00Z`);
  let instant = wallTime;
  for (let attempt = 0; attempt < 3; attempt++) {
    const parts = serbiaTimeParts(new Date(instant));
    const offset = Date.parse(`${localDate}T00:00:00Z`) - Date.parse(`${localDate}T00:00:00${parts.utcOffset}`);
    const next = wallTime - offset;
    if (next === instant) break;
    instant = next;
  }
  const resolved = serbiaTimeParts(new Date(instant));
  return resolved.localDate === localDate && resolved.localTime === '00:00:00'
    ? `${localDate}T00:00:00${resolved.utcOffset}` : null;
}

function serverTimeContext(now: Date): ServerTimeContext {
  const current = serbiaTimeParts(now);
  const localDay = new Date(`${current.localDate}T12:00:00Z`);
  const untilMonday = (8 - localDay.getUTCDay()) % 7 || 7;
  const dateAfter = (days: number) => new Date(localDay.getTime() + days * 86400000).toISOString().slice(0, 10);
  const startsAt = serbiaMidnight(dateAfter(untilMonday));
  const endsAt = serbiaMidnight(dateAfter(untilMonday + 7));
  return { ...current, nextCalendarWeek: startsAt && endsAt
    ? { startsAt, endsAt, inclusiveLastDate: dateAfter(untilMonday + 6) } : null };
}

function validTimestamp(value: unknown): value is string {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})$/.test(value)) return false;
  const instant = Date.parse(value);
  if (!Number.isFinite(instant)) return false;
  // Date.parse accepts some invalid calendar days by normalizing into the next
  // month. Validate the supplied civil date independently of its explicit offset.
  const offset = value.endsWith('Z') ? '+00:00' : value.slice(-6);
  const offsetMs = (offset[0] === '-' ? -1 : 1) * (Number(offset.slice(1, 3)) * 60 + Number(offset.slice(4))) * 60000;
  return new Date(instant + offsetMs).toISOString().slice(0, 19) === value.slice(0, 19);
}

// A bounded evidence check, not a natural-language date parser. Only a quoted,
// complete day-of-next-month expression is interpreted; alternatives remain
// with the provider. Never manufacture a start, hour or date for the writer.
function nextMonthDateEvidence(evidence: string, localDate: string): { date: string | null } | null {
  const letters = Object.fromEntries([... 'абвгдђежзијклљмнњопрстћуфхцчџш'].map((letter, i) =>
    [letter, ['a','b','v','g','d','đ','e','ž','z','i','j','k','l','lj','m','n','nj','o','p','r','s','t','ć','u','f','h','c','č','dž','š'][i]]));
  const text = evidence.toLowerCase().replace(/[а-яђјљњћџ]/gu, letter => letters[letter] ?? letter)
    .normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/\s+/g, ' ').trim();
  const match = text.match(/^(?:do\s+)?([\p{L}\d ]+?)\.?\s+(?:sledeceg|sljedeceg|narednog)\s+meseca(?:\s+u\s+\d{1,2}(?::\d{2})?\s*(?:h|sati|casova)?)?[.!]?$/u);
  if (!match) return null;
  const ordinals = ['prvog','drugog','treceg','cetvrtog','petog','sestog','sedmog','osmog','devetog','desetog',
    'jedanaestog','dvanaestog','trinaestog','cetrnaestog','petnaestog','sesnaestog','sedamnaestog','osamnaestog','devetnaestog',
    'dvadesetog','dvadeset prvog','dvadeset drugog','dvadeset treceg','dvadeset cetvrtog','dvadeset petog',
    'dvadeset sestog','dvadeset sedmog','dvadeset osmog','dvadeset devetog','tridesetog','trideset prvog'];
  const day = /^\d{1,2}$/.test(match[1]) ? Number(match[1]) : ordinals.indexOf(match[1]) + 1;
  if (!day) return null;
  const [year, month] = localDate.split('-').map(Number);
  const nextMonth = new Date(Date.UTC(year, month, 1));
  const result = new Date(Date.UTC(year, month, day));
  return { date: day > 31 || result.getUTCMonth() !== nextMonth.getUTCMonth() ? null : result.toISOString().slice(0, 10) };
}

function guardTimestampProposals(turn: ParsedTurn, input: string, activeFacts: any[], time: ServerTimeContext, pendingDeadlineQuestion = false, placeState: NeedPlaceState | null = null): ParsedTurn {
  const known = new Map(activeFacts.filter(f => f.status !== 'UNKNOWN').map(f => [f.fact_key, f.fact_value]));
  const deadlineProposal = turn.proposals.find(p => p.key === 'need.response_deadline');
  if (deadlineProposal) {
    const decision = decodeTaskApplicationDeadlineFact(deadlineProposal.value);
    const evidence = typeof deadlineProposal.evidence === 'string' ? deadlineProposal.evidence.trim() : '';
    const anchored = evidence.length >= 3 && input.toLocaleLowerCase('sr').includes(evidence.toLocaleLowerCase('sr'));
    // Gemini decides what the person meant; the server checks only provenance (a quote of this message) and the value.
    // "No deadline" is accepted as an answer to our deadline question; a concrete date may be volunteered at any time.
    const instant = decision?.kind === 'AT' ? Date.parse(decision.at) : NaN;
    const unchanged = decision && JSON.stringify(known.get('need.response_deadline')) === JSON.stringify(decision);
    const literal = decision?.kind === 'AT' && input.includes(decision.at) && evidence.includes(decision.at);
    const local = decision?.kind === 'AT' && Number.isFinite(instant) ? serbiaTimeParts(new Date(instant)) : null;
    const offset = decision?.kind === 'AT' ? decision.at.endsWith('Z') ? '+00:00' : decision.at.slice(-6) : '';
    const localMismatch = decision?.kind === 'AT' && !unchanged && !literal && local &&
      (`${local.localDate}T${local.localTime}` !== decision.at.slice(0, 19) || local.utcOffset !== offset);
    const relativeDays = /\bprekosutra\b/iu.test(evidence) ? 2 : /\bsutra\b/iu.test(evidence) ? 1 : /\bdanas\b/iu.test(evidence) ? 0 : null;
    const expectedRelativeDate = relativeDays === null ? null
      : new Date(Date.parse(`${time.localDate}T12:00:00Z`) + relativeDays * 86400000).toISOString().slice(0, 10);
    const nextMonth = nextMonthDateEvidence(evidence, time.localDate);
    const relativeMismatch = decision?.kind === 'AT' && !literal
      && (!unchanged && expectedRelativeDate !== null && local?.localDate !== expectedRelativeDate
        // A current quoted month correction must also validate re-emitted old
        // facts; equality with the snapshot is not evidence of understanding it.
        || anchored && nextMonth !== null && local?.localDate !== nextMonth.date);
    const expired = decision?.kind === 'AT' && instant <= Date.parse(time.nowUtc);
    if (!decision || !anchored || decision.kind === 'NONE' && !pendingDeadlineQuestion && !unchanged || expired || localMismatch || relativeMismatch) {
      turn = { ...turn, safety: turn.safety === 'REVIEW' ? 'REVIEW' : 'CLARIFY',
        proposals: turn.proposals.filter(p => p.key !== 'need.response_deadline'),
        dialogue: turn.safety === 'REVIEW' ? turn.dialogue : turn.dialogue ? { ...turn.dialogue, next: 'CLARIFY', questionKey: '' } : undefined,
        assistantMessage: 'Samo da proverim rok za prijave: da li ih primate do određenog datuma, ili prijave ostaju otvorene bez roka? 🙂' };
    }
  }
  const country = turn.proposals.find(p => p.key === 'need.task_country_code')?.value ?? known.get('need.task_country_code');
  // A relative kind and an explicit bound must describe the same calendar window; never replace a contradictory bound with a default.
  if (relativeScheduleConflict(turn.proposals, time)) return rejectRelativeSchedule(turn);
  // Validate the candidate after the existing KEEP/REPLACE settlement, not against a bound that this turn withdraws.
  // The projection is pure and does not authorize persistence. Validate the supplied timestamps below as before.
  const scheduleChanged = turn.proposals.some(p => ['need.schedule_kind','need.starts_at','need.ends_at'].includes(p.key));
  const projected = scheduleChanged ? settleAdmittedSchedule(turn, activeFacts, time, placeState) : turn;
  const effective = effectiveNeedFacts(activeFacts, projected);
  const start = calendarInstant(effective.get('need.starts_at'));
  const end = calendarInstant(effective.get('need.ends_at'));
  const suppliedStart = calendarInstant(turn.proposals.find(p => p.key === 'need.starts_at')?.value);
  const suppliedEnd = calendarInstant(turn.proposals.find(p => p.key === 'need.ends_at')?.value);
  const reversedBounds = scheduleChanged && (start !== null && end !== null && end <= start
    || suppliedStart !== null && suppliedEnd !== null && suppliedEnd <= suppliedStart);
  let calendarConflict = false;
  const invalid = turn.proposals.some(proposal => {
    if (!['need.starts_at', 'need.ends_at'].includes(proposal.key)) return false;
    const value = proposal.value;
    if (!validTimestamp(value)) return true;
    // A user's literal ISO instant may intentionally use UTC or another offset;
    // preserve it byte for byte. Check a current month correction before using
    // the unchanged-fact exception, so stale re-emission cannot defeat it.
    if (input.includes(value) && String(proposal.evidence ?? '').includes(value)) return false;
    // RS is the currently admitted market. Do not assign Belgrade to a different
    // explicitly selected country; its admission remains the database's job.
    if (country && country !== 'RS') return false;
    const local = serbiaTimeParts(new Date(value));
    const evidence = String(proposal.evidence ?? '').trim();
    const month = input.toLowerCase().includes(evidence.toLowerCase()) ? nextMonthDateEvidence(evidence, time.localDate) : null;
    if (month) {
      const latestBound = /^(?:do|до)\s/iu.test(evidence);
      const nextDay = month.date ? new Date(Date.parse(`${month.date}T12:00:00Z`) + 86400000).toISOString().slice(0, 10) : null;
      const wholeDay = !/\s(?:u|у)\s+\d/iu.test(evidence);
      const expected = proposal.key === 'need.ends_at' && latestBound && wholeDay && local.localTime === '00:00:00' ? nextDay : month.date;
      if (!month.date || proposal.key === 'need.starts_at' && latestBound || local.localDate !== expected) {
        calendarConflict = true;
        return true;
      }
    }
    if (known.get(proposal.key) === value) return false;
    return `${local.localDate}T${local.localTime}` !== value.slice(0, 19)
      || local.utcOffset !== (value.endsWith('Z') ? '+00:00' : value.slice(-6));
  });
  if (!invalid && !reversedBounds) return turn;
  // An offset error never silently moves the user's instant or drops another
  // answer. Keep a policy REVIEW intact; it cannot be downgraded by a time guard.
  return { ...turn, safety: turn.safety === 'REVIEW' ? 'REVIEW' : 'CLARIFY',
    proposals: turn.proposals.filter(p => !['need.schedule_kind', 'need.starts_at', 'need.ends_at', ...(reversedBounds ? ['need.title', 'need.description'] : [])].includes(p.key)),
    ...(turn.safety === 'REVIEW' ? {} : {
      dialogue: turn.dialogue ? { ...turn.dialogue, next: 'CLARIFY', questionKey: '' } : undefined,
      assistantMessage: reversedBounds ? 'Koji termin Vam odgovara? Kraj ne može biti pre početka ili u isto vreme.'
        : calendarConflict ? 'Da proverim: do kog datuma zadatak treba da bude završen?'
        : 'Kada bi Vam najviše odgovaralo? Recite dan i, ako možete, okvirno vreme.',
    }) };
}

function response(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json', 'Cache-Control': 'no-store',
      ...(status === 503 && body.code === AI_CREDITS_UNAVAILABLE ? { [AI_AVAILABILITY_HEADER]: AI_CREDITS_UNAVAILABLE, 'Access-Control-Expose-Headers': AI_AVAILABILITY_HEADER } : {}) },
  });
}

const object = (value: unknown): value is Record<string, any> => !!value && typeof value === 'object' && !Array.isArray(value);
const exact = (value: unknown, keys: string[]) => object(value) && Object.keys(value).length === keys.length && keys.every(key => Object.hasOwn(value, key));
const isUuid = (value: unknown): value is string => typeof value === 'string' && uuidPattern.test(value);
const sameUuid = (value: unknown, expected: string) => isUuid(value) && value.toLowerCase() === expected.toLowerCase();

// What an operator log may say about a failed provider call: the class of the failure, from a closed
// list. Never the thrown text. A JSON parse error quotes the provider output it choked on, a runtime
// network error quotes its request, and a text that is merely shaped like one of our names proves
// nothing about where it came from. A name that is not listed is logged as UNKNOWN.
const OWN_FAILURE_NAMES = new Set([AI_CREDITS_UNAVAILABLE, 'AI_CLAIM_INVALID', 'AI_CONTEXT_INVALID', 'AI_CONTEXT_TOO_LARGE', 'AI_LEGACY_PERSIST_FAILED',
  'AI_MANUAL_ONLY_FACT_REJECTED', 'AI_PAYLOAD_EMPTY', 'AI_PAYLOAD_TOO_LARGE', 'AI_PRICE_RETRACTION_CONFLICT', 'AI_STREAM_INCOMPLETE',
  'AI_STREAM_INVALID', 'AI_STREAM_REJECTED', 'AI_STREAM_STOPPED', 'AI_STREAM_TOO_LARGE', 'AI_STREAM_UNAVAILABLE',
  'AI_TEST_ACCOUNTING_UNCONFIRMED', 'AI_TEST_BUDGET_UNAVAILABLE', 'AI_TRANSPORT_STOPPED', 'AI_TURN_RECEIPT_INVALID', 'AI_V2_FACT_INVALID', 'AI_V2_OUTPUT_INVALID',
  'ASSISTANT_MESSAGE_INVALID', 'ASSISTANT_MESSAGE_MISSING', 'PROVIDER_HTTP_FAILED', 'PROVIDER_OUTPUT_MISSING']);
const RUNTIME_FAILURE_CLASSES: Record<string, string> = { SyntaxError: 'OUTPUT_NOT_JSON', TypeError: 'RUNTIME_TYPE_ERROR',
  RangeError: 'RUNTIME_RANGE_ERROR', AbortError: 'ABORTED', TimeoutError: 'TIMED_OUT' };
function providerFailureClass(error: unknown): string {
  if (error instanceof GeminiSafetyBlockedError) return 'GEMINI_SAFETY_BLOCKED';
  const thrown = object(error) ? error : {};
  if (typeof thrown.message === 'string' && OWN_FAILURE_NAMES.has(thrown.message)) return thrown.message;
  return typeof thrown.name === 'string' && Object.hasOwn(RUNTIME_FAILURE_CLASSES, thrown.name) ? RUNTIME_FAILURE_CLASSES[thrown.name] : 'UNKNOWN';
}

/** Bounds both fetch and body consumption. Abort does not prove remote rollback. */
async function boundedJson(input: string | Request, init: RequestInit = {}, limit = 524288, timeout = 8000, parent?: AbortSignal, omitErrorBody = false) {
  const controller = new AbortController();
  let expired = false;
  let timer: ReturnType<typeof setTimeout>;
  let rejectStopped: (reason: Error) => void = () => {};
  const stopped = new Promise<never>((_resolve, reject) => { rejectStopped = reject; });
  const stop = () => { expired = true; controller.abort(); rejectStopped(new Error('AI_TRANSPORT_STOPPED')); };
  if (parent?.aborted) stop();
  else parent?.addEventListener('abort', stop, { once: true });
  timer = setTimeout(stop, timeout);
  const work = async () => {
    if (expired) throw new Error('AI_TRANSPORT_STOPPED');
    const result = typeof input === 'string'
      ? await fetch(input, { ...init, signal: controller.signal, redirect: 'error' }) : input;
    if (expired || result instanceof Response && result.redirected) throw new Error('AI_TRANSPORT_STOPPED');
    if (omitErrorBody && result instanceof Response && !result.ok) {
      void result.body?.cancel().catch(() => {});
      return { ok: false, status: result.status, data: null };
    }
    const size = result.headers.get('content-length');
    if (size !== null && (!/^\d+$/.test(size) || Number(size) > limit)) throw new Error('AI_PAYLOAD_TOO_LARGE');
    const reader = result.body?.getReader();
    if (!reader) throw new Error('AI_PAYLOAD_EMPTY');
    const chunks: Uint8Array[] = []; let count = 0;
    try {
      while (true) {
        const part = await Promise.race([reader.read(), stopped]);
        if (expired) throw new Error('AI_TRANSPORT_STOPPED');
        if (part.done) break;
        count += part.value.byteLength;
        if (count > limit) throw new Error('AI_PAYLOAD_TOO_LARGE');
        chunks.push(part.value);
      }
    } finally { if (expired || count > limit) void reader.cancel().catch(() => {}); }
    const bytes = new Uint8Array(count); let offset = 0;
    for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.byteLength; }
    const data = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(bytes));
    return { ok: result instanceof Response ? result.ok : true, status: result instanceof Response ? result.status : 200, data };
  };
  try { return await Promise.race([work(), stopped]); }
  finally { clearTimeout(timer); parent?.removeEventListener('abort', stop); }
}

const userWindows = new Map<string, { times: number[]; busy: boolean }>();
function admitUser(accountId: string) {
  const now = Date.now();
  for (const [id, value] of userWindows) if (!value.busy && !value.times.some(time => time > now - 60000)) userWindows.delete(id);
  let value = userWindows.get(accountId);
  if (!value) {
    if (userWindows.size >= 2000) return null;
    value = { times: [], busy: false }; userWindows.set(accountId, value);
  }
  value.times = value.times.filter(time => time > now - 60000);
  if (value.busy || value.times.length >= 6) return null;
  value.times.push(now); value.busy = true;
  return () => { value!.busy = false; };
}

function validTurn(value: unknown, conversationId: string, requestId: string) {
  if (!exact(value, ['conversationId', 'clientRequestId', 'state', 'turnId', 'retryAllowed', 'receipt']) ||
    !sameUuid(value.conversationId, conversationId) || !sameUuid(value.clientRequestId, requestId) ||
    !['ABSENT', 'PROCESSING', 'SUCCEEDED', 'FAILED'].includes(value.state) || typeof value.retryAllowed !== 'boolean') return false;
  if (value.state === 'ABSENT') return value.turnId === null && value.receipt === null;
  if (!isUuid(value.turnId)) return false;
  if (value.state !== 'SUCCEEDED') return value.receipt === null && (value.state !== 'PROCESSING' || value.retryAllowed === false);
  const r = value.receipt;
  return !value.retryAllowed && exact(r, ['userMessageId', 'assistantMessageId', 'proposedCount', 'safety', 'schemaVersion', 'authoritative']) &&
    isUuid(r.userMessageId) && isUuid(r.assistantMessageId) && r.userMessageId !== r.assistantMessageId &&
    Number.isSafeInteger(r.proposedCount) && r.proposedCount >= 0 && r.proposedCount <= MAX_AI_NEED_FACT_V2_PROPOSALS &&
    ['ALLOW', 'CLARIFY', 'REVIEW', 'BLOCK'].includes(r.safety) && r.schemaVersion === NEED_FACT_SCHEMA_V2 && r.authoritative === true &&
    (r.safety !== 'BLOCK' || r.proposedCount === 0);
}
const turnResponse = (turn: any) => response(turn.state === 'SUCCEEDED' ? 200 : turn.state === 'PROCESSING' ? 202 : 409, turn);

/** AI-7: what the server knows about the map and the review (slot names and one flag, never coordinates). */
type NeedPlaceState = { confirmedSlots: string[]; reviewPrepared: boolean };
function claimPlaceState(value: unknown): NeedPlaceState | null {
  if (!exact(value, ['confirmedSlots', 'reviewPrepared']) || typeof value.reviewPrepared !== 'boolean' || !Array.isArray(value.confirmedSlots)
    || value.confirmedSlots.length > 22 || value.confirmedSlots.some((slot: unknown) => typeof slot !== 'string'
      || !/^(?:start|end|serviceArea|waypoints\/(?:1?\d|20))$/.test(slot))) return null;
  return { confirmedSlots: [...value.confirmedSlots], reviewPrepared: value.reviewPrepared };
}

/** ROOT MASTER 09.12.2026: the last accepted classification of this conversation (SQL hint table), so Gemini keeps one identity. */
type NeedPriorClassification = { current: boolean; decisions: Array<Record<string, unknown>> };
function claimPriorClassification(value: unknown): NeedPriorClassification | null {
  if (!exact(value, ['current', 'decisions']) || typeof value.current !== 'boolean' || !Array.isArray(value.decisions)
    || value.decisions.length < 1 || value.decisions.length > 2) return null;
  const text = (v: unknown) => typeof v === 'string' && v.length >= 1 && v.length <= 160;
  const ok = value.decisions.every((d: any) => d && typeof d === 'object' && !Array.isArray(d)
    && Object.keys(d).every(k => ['mode','action','categoryId','categoryLabel','parentId','parentLabel','path'].includes(k))
    && ['ON_SITE','REMOTE'].includes(d.mode) && ['REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH'].includes(d.action)
    && ['categoryId','categoryLabel','parentId','parentLabel'].every(k => d[k] === undefined || text(d[k]))
    && (d.path === undefined || Array.isArray(d.path) && d.path.length <= 32 && d.path.every((step: any) => step && text(step.label))));
  return ok ? { current: value.current, decisions: value.decisions } : null;
}

function validClaimContext(context: unknown) {
  // `placeState` (AI-7, ai7_turn_state_20261206.sql) and `classification` (classification_continuity_20261209.sql)
  // are optional so this Edge works before and after those SQL packages.
  const withClassification = exact(context, ['schemaVersion', 'history', 'activeFacts', 'placeState', 'classification']);
  if (withClassification && context.classification !== null && !claimPriorClassification(context.classification)) return false;
  const withPlace = withClassification || exact(context, ['schemaVersion', 'history', 'activeFacts', 'placeState']);
  if (withPlace && !claimPlaceState(context.placeState)) return false;
  if (!withPlace && !exact(context, ['schemaVersion', 'history', 'activeFacts']) || context.schemaVersion !== NEED_FACT_SCHEMA_V2 ||
    !Array.isArray(context.history) || context.history.length > 40 || !Array.isArray(context.activeFacts) || context.activeFacts.length > 64) return false;
  return context.history.every((row: unknown) => exact(row, ['role', 'body', 'sequence_no']) &&
    ['USER', 'ASSISTANT', 'SYSTEM'].includes(row.role) && typeof row.body === 'string' && row.body.length <= 6000 &&
    Number.isSafeInteger(row.sequence_no) && row.sequence_no > 0) &&
    context.activeFacts.every((row: unknown) => exact(row, ['fact_key', 'fact_value', 'value_type', 'display_value', 'fact_schema_version', 'status', 'source', 'created_at']) &&
      isAiProposableNeedFactV2Key(row.fact_key) && row.fact_schema_version === NEED_FACT_SCHEMA_V2);
}

function geminiText(payload: any): string | null {
  for (const candidate of payload?.candidates ?? []) {
    for (const part of candidate?.content?.parts ?? []) {
      if (typeof part?.text === 'string' && part.text.trim()) return part.text;
    }
  }
  return null;
}

async function postgrest(
  url: string,
  apiKey: string,
  authorization: string,
  path: string,
  init: RequestInit = {},
) {
  return fetch(`${url}/rest/v1/${path}`, {
    ...init,
    headers: {
      apikey: apiKey,
      Authorization: authorization,
      'Content-Type': 'application/json',
      ...(init.headers ?? {}),
    },
  });
}

function legacyProviderSchema() {
  return {
    type: 'OBJECT',
    additionalProperties: false,
    properties: {
      safety: { type: 'STRING', enum: ['ALLOW', 'CLARIFY', 'REVIEW', 'BLOCK'] },
      assistantMessage: { type: 'STRING' },
      facts: {
        type: 'ARRAY',
        maxItems: 10,
        items: {
          type: 'OBJECT',
          additionalProperties: false,
          properties: {
            key: { type: 'STRING', enum: LEGACY_FACT_KEYS },
            value: { type: 'STRING' },
            confidence: { type: 'NUMBER', minimum: 0, maximum: 1 },
            evidence: { type: 'STRING' },
          },
          required: ['key', 'value', 'confidence', 'evidence'],
        },
      },
    },
    required: ['safety', 'assistantMessage', 'facts'],
  };
}

// A description is part of the exact frozen provider schema, so recovery never
// reinterprets an old in-flight request after a deployment or flag change.
const MIXED_GEOGRAPHY_SCHEMA_DESCRIPTION = 'NEED_EXECUTION_ALTERNATIVES_V1: explicit acceptsRemote boolean on STATIONARY or AREA_BASED; one service, two alternatives.';
function v2ProviderSchema(maxProposals = 12, mixedExecution = false) {
  return withConversationIntentSchema({
    type: 'OBJECT',
    additionalProperties: false,
    properties: {
      safety: { type: 'STRING', enum: ['ALLOW', 'CLARIFY', 'REVIEW', 'BLOCK'] },
      assistantMessage: { type: 'STRING' },
      dialogue: { type: 'OBJECT', additionalProperties: false,
        // Gemini rejects an empty string enum member. Keep the internal no-question
        // marker at the decoder boundary; only the nonempty sentinel travels on wire.
        properties: Object.fromEntries(Object.entries(DIALOGUE_VALUES).map(([key, values]) =>
          [key, { type: 'STRING', enum: values.map(value => value === '' ? 'NONE' : value) }]).concat([['scheduleLimits', { type: 'STRING', enum: SCHEDULE_LIMITS }]])),
        required: [...Object.keys(DIALOGUE_VALUES), 'scheduleLimits'] },
      facts: {
        type: 'ARRAY',
        maxItems: maxProposals,
        items: {
          type: 'OBJECT',
          additionalProperties: false,
          properties: {
            key: { type: 'STRING', enum: INTERVIEW_NEED_FACT_V2_KEYS },
            // JSON encoded as a string keeps Gemini/OpenAI structured-output
            // contracts provider-neutral. Edge parses it back to real JSON and
            // PostgreSQL remains the final type/range/enum authority.
            valueJson: { type: 'STRING', ...(mixedExecution ? { description: MIXED_GEOGRAPHY_SCHEMA_DESCRIPTION } : {}) },
            displayValue: { type: 'STRING' },
            confidence: { type: 'NUMBER', minimum: 0, maximum: 1 },
            evidence: { type: 'STRING' },
          },
          required: ['key', 'valueJson', 'displayValue', 'confidence', 'evidence'],
        },
      },
    },
    required: ['safety', 'assistantMessage', 'facts', 'dialogue'],
  });
}

function needRuntimeContext(activeFacts: any[], timeContext: ServerTimeContext) {
  // Defense in depth if the context transport returns rows outside its query
  // allowlist. This filters structured facts, not arbitrary conversation text.
  const known = activeFacts.filter((fact) => aiContextFactKeySet.has(fact?.fact_key)).map((fact) => ({
    key: fact.fact_key,
    value: fact.fact_value,
    status: fact.status,
  }));
  return [
    `Serverski vremenski kontekst za trenutni unos u Srbiji: ${JSON.stringify(timeContext)}.`,
    `Aktuelne server-side činjenice: ${JSON.stringify(known)}`,
  ].join(' ');
}

/** What each required fact is, in the person's words: the AI state names it, and the one fallback asks it. Not a script of questions. */
const NEED_MISSING_WORDS: Record<string, string> = {
  'need.title': 'kratak naslov zadatka', 'need.description': 'šta tačno treba da se uradi', 'need.category': 'vrsta posla',
  'need.people_needed': 'koliko ljudi Vam treba', 'need.price_mode': 'da li imate okvirni budžet ili želite ponude',
  'need.price_rsd': 'okvirni budžet u dinarima', 'need.price_basis': 'da li je budžet ukupan, po osobi ili po satu',
  'need.schedule_kind': 'kada to treba da bude urađeno', 'need.starts_at': 'kada zakazani termin počinje',
  'need.task_country_code': 'u kojoj državi je zadatak', 'need.task_geography': 'gde se zadatak obavlja',
  'need.handoff': 'kako želite da preuzmete rezultat: digitalno, slanjem ili lično',
};

/** The required facts of a NEED draft that the given facts do not hold yet (the same rule as before, in one place). */
function needMissingFacts(facts: Map<string, unknown>): string[] {
  const geography = facts.get('need.task_geography') as any;
  return [...new Set(['need.description', 'need.people_needed', 'need.price_mode',
    ...(facts.get('need.price_mode') === 'MY_PRICE' ? ['need.price_rsd', ...(Number(facts.get('need.people_needed')) > 1 ? ['need.price_basis'] : [])] : []),
    'need.schedule_kind', ...(facts.get('need.schedule_kind') === 'FIXED_WINDOW' ? ['need.starts_at'] : []),
    'need.task_country_code', 'need.task_geography',
    ...((geography?.mode === 'REMOTE' || geography?.acceptsRemote === true) && !decodeServiceHandoff(facts.get('need.handoff')) ? ['need.handoff'] : []),
    ...Object.entries(NEED_FACT_V2_DEFINITIONS).filter(([, definition]) => definition.requiredForDraft).map(([key]) => key)])]
    .filter(key => !facts.has(key) || key === 'need.handoff' && !decodeServiceHandoff(facts.get(key)));
}

/**
 * The map step as the server knows it (AI-7): `null` when the turn context carries no place state (older SQL), otherwise whether a
 * point of the CURRENT place still waits on the map. Points confirmed for an earlier place never count (SQL compares the binding), and
 * a reply that changes the place makes them stale again.
 */
function mapStepPending(place: { geography: any }, placeState: NeedPlaceState | null, placeChanged = false): boolean | null {
  if (!place.geography || place.geography.mode === 'REMOTE') return false;
  if (!placeState) return null;
  const done = placeChanged ? [] : confirmedSlots(place.geography, { points: placeState.confirmedSlots.map(slot => ({ slot })) });
  return placeSlots(place.geography).some(slot => !done.includes(slot));
}

/** The true next step once nothing required is missing: the map while a point waits there, otherwise the review. */
function needNextStepMessage(place: { geography: any; exactAddress: string | null }, mapPending: boolean | null = null): string {
  return place.geography && place.geography.mode !== 'REMOTE' && mapPending !== false
    ? 'Hvala, to već imam 🙂 Sledeći korak je mesto na mapi: označite ga i potvrdite, a pregled zadatka se zatim pojavljuje sam.'
    : 'Hvala, to već imam 🙂 Pregled zadatka pojaviće se čim ga server potvrdi, a ništa se ne objavljuje bez Vaše potvrde.';
}

/**
 * Owner, 06.12.2026: the model is told where the task stands BEFORE this message, so it asks what is really missing, phrases it
 * itself and never claims a step the app has not taken. The state is semantic only: no coordinates, no private address, no ids.
 * What the person says in this message wins over it; the server recomputes the state after the reply (guardConversationTurn).
 */
function needProcessState(activeFacts: any[], timeContext: ServerTimeContext, placeState: NeedPlaceState | null = null): string {
  const known = activeFacts.filter(fact => fact?.status !== 'UNKNOWN');
  const facts = new Map(known.map(fact => [fact.fact_key, fact.fact_value]));
  if (!facts.has('need.task_country_code')) facts.set('need.task_country_code', 'RS');
  // One worker unless the work clearly needs a crew (commonInstruction): the count is not a question by itself.
  if (!facts.has('need.people_needed')) facts.set('need.people_needed', 1);
  const missing = needMissingFacts(facts);
  const geography = facts.get('need.task_geography') as any;
  const place = { geography: geography && typeof geography === 'object' ? geography : null,
    exactAddress: typeof facts.get('need.exact_address') === 'string' ? facts.get('need.exact_address') as string : null };
  const restComplete = !missing.some(key => key !== 'need.task_geography');
  // A relative day said on an earlier date ("sutra" yesterday) no longer means the same day: the person is asked, naturally.
  const relative = known.find(fact => fact.fact_key === 'need.schedule_kind' && ['TODAY_FLEXIBLE', 'TOMORROW_FLEXIBLE', 'WEEK_FLEXIBLE'].includes(String(fact.fact_value)));
  const saidOn = relative && typeof relative.created_at === 'string' && Number.isFinite(Date.parse(relative.created_at))
    ? serbiaTimeParts(new Date(relative.created_at)).localDate : null;
  return [
    'STANJE PROCESA PRE OVE PORUKE (ono što korisnik kaže u ovoj poruci ima prednost; ne pitajte za ono što upravo daje):',
    missing.length
      ? `Za nacrt još nedostaje: ${missing.map(key => NEED_MISSING_WORDS[key] ?? key).join('; ')}. Naslov i vrstu posla određujete sami iz opisa; za ostalo pitajte najviše jedno, svojim rečima.`
      : 'Svi obavezni podaci za nacrt su poznati; ne tražite opcione detalje.',
    placeStateForAi(place, restComplete),
    ...needStepState(place, placeState, !missing.length),
    ...(saidOn && saidOn !== timeContext.localDate
      ? [`Termin „${relative.fact_value === 'TODAY_FLEXIBLE' ? 'danas' : relative.fact_value === 'TOMORROW_FLEXIBLE' ? 'sutra' : 'ove nedelje'}“ je rečen ${saidOn.split('-').reverse().join('.')}, a danas je ${timeContext.localDate.split('-').reverse().join('.')}: kratko proverite koji dan korisnik misli i zabeležite ga ponovo.`] : []),
    'Dalje: kada su podaci poznati, aplikacija nudi mapu; korisnik na njoj označava i potvrđuje tačke (zadatak na daljinu nema mapu); pregled se zatim pojavljuje sam i ništa se ne objavljuje bez korisnikove potvrde.',
    placeState
      ? 'O mapi i pregledu tvrdite samo ono što piše u ovom stanju i recite koji je sledeći korak; objava se nikada ne dešava bez korisnikove potvrde.'
      : 'Da li je mapa otvorena, tačka potvrđena ili pregled pripremljen vidi samo aplikacija: nikada ne tvrdite da je nešto od toga urađeno; recite koji je sledeći korak. Ne recite da je nacrt ili pregled spreman ili pripremljen: pregled se pojavljuje sam kada su tačke na mapi potvrđene, pa je za zadatak na fizičkom mestu sledeći korak mapa ako mesto na njoj još nije potvrđeno.',
    'Sat koji može biti ujutru ili uveče: ako ga priroda zadatka ili razgovor jasno određuje, zabeležite to značenje i navedite ga u odgovoru da ga korisnik vidi. Ako su obe mogućnosti stvarno podjednako verovatne, pitajte jednom. Ako korisnik na to ne odgovori ili traži da nastavi, ne ponavljajte pitanje i ne izmišljajte sat: zabeležite samo dan, bez sata, izgovoreni sat ostavite u opisu i jednom kratko recite da sat može da doda ili ispravi pre objave.',
  ].join(' ');
}

const SLOT_NAME: Record<string, string> = { start: 'polazište', end: 'odredište', serviceArea: 'područje rada' };
const slotName = (slot: string, geography: any) => slot === 'start' && geography?.mode === 'STATIONARY' ? 'mesto zadatka'
  : SLOT_NAME[slot] ?? `stanica ${Number(slot.split('/')[1]) + 1}`;

/** AI-7: the map and the review as the server holds them before this message (only when the turn context carries them). */
function needStepState(place: { geography: any }, placeState: NeedPlaceState | null, complete: boolean): string[] {
  if (!placeState || !place.geography) return [];
  const remote = place.geography.mode === 'REMOTE';
  const slots = remote ? [] : placeSlots(place.geography);
  const done = remote ? [] : confirmedSlots(place.geography, { points: placeState.confirmedSlots.map(slot => ({ slot })) });
  const map = remote ? '' : !done.length ? 'Na mapi još nije potvrđena nijedna tačka.'
    : done.length === slots.length ? 'Sve tačke na mapi korisnik je potvrdio.'
      : `Na mapi je potvrđeno: ${done.map(slot => slotName(slot, place.geography)).join(', ')}; još nije: ${slots.filter(slot => !done.includes(slot)).map(slot => slotName(slot, place.geography)).join(', ')}.`;
  const review = placeState.reviewPrepared
    ? 'Pregled zadatka je pripremljen u aplikaciji za ove podatke; ako ova poruka nešto promeni, aplikacija ga priprema ponovo.'
    // Conditions met is not a prepared review: the app prepares it on its own and that can still fail or wait (e.g. photos).
    : complete && (remote || done.length === slots.length)
      ? 'Pregled zadatka još nije pripremljen; uslovi za njega su ispunjeni i sledeći korak je pregled u aplikaciji. Ne tvrdite da je spreman niti da se upravo priprema.'
      : 'Pregled zadatka još nije pripremljen.';
  return [map, review].filter(Boolean);
}

function commonInstruction() {
  return [
    interviewVoiceInstruction(),
    needConversationInstruction(),
    'UNKNOWN nije potvrđeno.',
    'Broj predmeta nije broj ljudi. Običan kućni/zanatski zadatak: jedan izvršilac osim izričitog drugog broja. Nejasnu ekipu/težak teret razjasnite.',
    'Identitet je samostalno naveden; provera dokumenta, selfija ili KYC nije dostupna. Licence/KYC nisu podržani: bez need.required_licenses, need.verified_identity_required, tvrdnje o ovlašćenju/proveri ili prebacivanja tih zahteva u opis/filtere. Na zahtev objasnite ograničenje; običan zadatak može da se nastavi bez tih zahteva. Stare uslove ne brišite prećutno.',
    'Vreme: serverski Europe/Belgrade i pomak za konkretan datum; sačuvajte izričit ISO instant. Nejasnu zonu razjasnite, ne izmišljajte sat/trajanje/kraj. Korisniku prikažite poslednji uključeni dan, ne isključivu sledeću ponoć.',
    'Prirodni datumi: „do desetog sledećeg meseca“ znači 10. dan narednog kalendarskog meseca prema server localDate, i preko promene godine. To je krajnji rok, ne početak zadatka. Sačuvajte poznatu granicu; ne izmišljajte drugu. Rok za prijave bez navedenog sata je kraj tog lokalnog dana; ne pitajte za sat. „Ne sutra, ipak prekosutra“ menja raniji termin istog zadatka; ostale činjenice ostaju.',
    ...(applicationDeadlineEnabled() ? ['ROK ZA PRIJAVE: ne pitajte za rok prijava; ako ga korisnik sam pomene, zabeležite ga. Bez pomena, rok ne postoji.'] : []),
    ...(applicationDeadlineEnabled() ? ['need.response_deadline: samo izričit rok PRIJAVE {"kind":"AT","at":"ISO sa pomakom"}, uklanjanje {"kind":"NONE"}; citat tekuće poruke. Nepomenut rok nije NONE. Ako korisnik kaže samo dan, rok je kraj tog dana (23:59:59 po lokalnom vremenu) i ne pitajte posebno za sat; termin zadatka nije rok prijave.'] : []),
    'Mapu/fotografije vodi aplikacija; stanje znate samo ako je priloženo. Bez ponovnih potvrda, izmišljenog stanja, privatnih adresa, JSON-a ili internih pravila u odgovoru.',
    'need.title: kratak i prirodan, do 6 reči, šta treba + glavna odrednica (npr. „Pomoć pri selidbi, 4 radnika“); bez adrese, cene, datuma i imena. need.title/need.description su javni: bez kućnog broja, telefona, mejla, linka ili naloga na mrežama. Mesto (grad, naselje, ulica, objekat) ne pišite u need.title/need.description: ono je posebno javno polje need.task_geography i prikazuje se uz zadatak, pa pomeranje pina na mapi ne sme da ostavi drugo mesto u opisu; tačna adresa ide samo na mapu. Ako korisnik napiše telefon ili kontakt, ne upisujte ga i kratko recite da se kontakti razmenjuju u porukama posle Dogovora.',
  ];
}

function legacyInstruction(activeFacts: any[], timeContext: ServerTimeContext) {
  return [
    'Vi ste USKOČI razgovorni AI asistent koji vodi korisnika kroz unos jednog Zadatka.',
    ...commonInstruction(),
    'Iz NAJNOVIJE poruke izdvojite samo podržane legacy činjenice.',
    'evidence mora biti kratak doslovan isečak najnovije korisnikove poruke.',
    needRuntimeContext(activeFacts, timeContext),
  ].join(' ');
}

function v2Instruction(activeFacts: any[], timeContext: ServerTimeContext, finishPresentation = false, includeRuntime = true, mixedExecution = false) {
  // Only model-relevant type/requirement information; mobile labels and repeated
  // property names are not part of the conversation instruction.
  const registry = INTERVIEW_NEED_FACT_V2_KEYS.map(key => {
    const definition = NEED_FACT_V2_DEFINITIONS[key];
    return `${key}:${definition.valueType}${definition.requiredForDraft ? ' required' : ''}${definition.privacyClass === 'PRIVATE' ? ' private' : ''}`;
  }).join(', ');
  return [
    'CONVERSATIONAL TASK INTAKE: Understand the situation behind the request. NO fixed order for scope, place, time, people or budget. Leave optional unanswered details for agreement. When a correction changes something mentioned in the saved description, update that claim. Ask about "okvirni budžet ili ponude", not a predetermined price. When business essentials are clear, dialogue.next=REVIEW; actual review and publication remain separate.',
    ...commonInstruction(),
    needConversationIntentInstruction(),
    'ROLE BOUNDARY: For a provider offer return dialogue.next=ANSWER and no task facts; follow the intent instruction for mixed requests. The app offers the actual switch, never the model.',
    'Scope: clarify only distinctions that affect the work. Preserve stated scope, access, equipment and conditions in the public description/critical_conditions or private access_notes as appropriate. On explicit scope replacement, rewrite the complete title and description from the correction and still-valid facts; remove contradicted claims. A date, price or location correction alone does not replace the task. Omit unchanged facts and public copy.',
    'need.people_needed: integer 1..50; default 1 for ordinary individual work. For unclear team work, ask rather than guess.',
    'need.category: natural action+object, without path, place, price, date, quantity or generic fallback. Preserve specialties that affect who can do the work. facts: new/changed schema keys; valueJson encodes the registered type. evidence: short verbatim USER quote; synthesized title/description may use "Sinteza potvrđenih činjenica i razgovora". An acknowledgement alone is not a fact update.',
    'dialogue.next: ASK=one missing fact with questionKey; CLARIFY=ambiguity, including known description; ACK=correction without question; ANSWER=explanation; REVIEW=business essentials clear, an internal intent only. Non-ASK questionKey=NONE.',
    'Finish-only adds no conditions or changed values. Only missing title/category may derive from clear saved description, with its literal excerpt as evidence. taskRelation CONTINUE=initial/same task; DIFFERENT_TASK=explicit separate task, keep this draft and direct to Novi zadatak; UNCLEAR=ask intent. Replacing the work in this draft requires deciding which old price/time/place remain; until clear use CONTINUE/CLARIFY, facts [], one question. Never silently transfer/erase terms.',
    'Price: MY_PRICE requires positive whole RSD; OFFERS requests offers. EUR/other currency requires a user-confirmed RSD amount or offers; never store the foreign numeral or an unconfirmed conversion. Bare amount defaults to RSD unless context says otherwise. need.price_basis: TOTAL=whole job, PER_PERSON=each person, HOURLY=each person/hour. Store unit amount; clarify ambiguous multi-person/team-hour prices, never divide silently. Day rates unsupported. If duration is known, propose a total in RSD and ask for approval; do not claim the daily rate was recorded. TOTAL partial-team price=round(total × offered people / requested people), explain only on request.',
    'dialogue.priceUnit: WHOLE_JOB / PER_HOUR / PER_TEAM_HOUR / PER_DAY / UNSPECIFIED. An amount-only correction preserves known currency, basis, people and time; clarify only if its target is unclear.',
    'need.schedule_kind: FIXED_WINDOW=required start, end only if stated; FLEXIBLE=flexible choice with zero, one or two bounds; TODAY_FLEXIBLE/TOMORROW_FLEXIBLE=no fixed hour, WEEK_FLEXIBLE=current calendar week. REMOTE_ANYTIME=samo kada korisnik izričito naglasi da nema nikakvog termina ili roka za rad na daljinu. REMOTE je isključivo način rada na daljinu u geografiji: online sastanak ili čas u zakazano vreme je FIXED_WINDOW; remote posao sa rokom je FLEXIBLE. A scheduled event/required working interval is fixed; a result/delivery deadline is FLEXIBLE, ends_at only. A choice within hours has both bounds; earliest start has only starts_at; "po dogovoru" is FLEXIBLE without bounds. A day without an hour is a flexible choice during that day, not a fixed appointment: "u petak" = FLEXIBLE, local midnight to next midnight; "do petka" = FLEXIBLE with only the exclusive midnight after Friday; "od petka" = FLEXIBLE, Friday midnight only. Only an explicitly required all-day work interval or all-day event is FIXED_WINDOW at both midnights. Use date-specific local offsets and server nextCalendarWeek. A date correction preserves required hours unless changed. Duration belongs in description. If the person asks to start as soon as possible before a deadline, store FLEXIBLE from today to that deadline. Ask about hours only if meaning genuinely unclear; do not invent bounds.',
    'dialogue.scheduleLimits: REPLACE samo kada korisnik u OVOJ poruci namerno menja vremensko ograničenje tako da neka već poznata granica više ne važi (rok mu više nije bitan, dogovoriće se sa izvršiocem, ostaje samo početak ili samo rok, drugi period). Tada u facts navedite need.schedule_kind i svaku granicu koja i dalje važi; poznata granica koju ne navedete se uklanja. KEEP u svim ostalim slučajevima, i kada poruka ne govori o vremenu ili samo ne ponavlja poznatu granicu: tada poznate granice ostaju.',
    'dialogue.schedulePattern: FLEXIBLE_RANGE=only a genuinely bounded choice, even while clarifying; SINGLE=one continuous time or today/tomorrow/this week; REPEATED=separate days/shifts; UNSPECIFIED=open-ended or entirely flexible timing, or no scheduling intent. Do not claim unsupported repeated schedules saved.',
    'need.task_geography: only mode/start/end/waypoints/serviceArea' + (mixedExecution ? '/acceptsRemote' : '') + '; points only label/city/area. STATIONARY=one worksite, POINT_TO_POINT=both ends of a route, MULTI_STOP=ordered stops, AREA_BASED=area (start/serviceArea), REMOTE=no work points. Keep city, neighborhood, street/landmark in nominative Serbian. Infer city from an unambiguous place; ask only when unclear. Keep every named POI/street in label; for stationary lookup propose private need.exact_address with the landmark/city. City-only/whole-city/center is sufficient for map selection; do not repeat street questions. Do not invent transport for moving help at one site. need.task_country_code=RS for Serbian tasks.',
    ...(mixedExecution ? ['For explicitly interchangeable online or on-site execution of one task, use physical STATIONARY or AREA_BASED plus acceptsRemote=true. Keep that choice in unrelated location corrections; use explicit false when user removes remote. A job requiring a physical step is not a mixed alternative.'] : []),
    'If need.title or need.description still names a place (older draft), propose both without it when you next change them; never ask for the place again when need.task_geography is EXPLICIT_USER_ANSWER (confirmed on the map).',
    'Public points use privacy-safe street/POI; exact address/access notes use private facts, never copied between stops. Stationary need.exact_address may be the stated street/landmark without number for lookup. Known city+landmark lets the app geocode and user check the map: no invented coordinates, prose geocoding or repeated interview. Provider pickup/shipping belongs to need.handoff, not a work pin.',
    `Fact types; required = complete-draft requirement, not a repeated question: ${registry}`,
    ...(includeRuntime ? [needRuntimeContext(activeFacts, timeContext), needFinishContext(activeFacts, finishPresentation)] : []),
  ].join('\n');
}

function needFinishContext(activeFacts: any[], finishPresentation: boolean) {
  const known = new Map(activeFacts.filter(f => f.status !== 'UNKNOWN').map(f => [f.fact_key, f.fact_value]));
  const description = known.get('need.description');
  const missingPresentation = ['need.title', 'need.category'].filter(key => !known.has(key));
  return (finishPresentation && missingPresentation.length && typeof description === 'string' && description.trim() ? [
      `Završetak istog zadatka. Iz postojećeg need.description u serverskim činjenicama dopunite samo ${missingPresentation.join(', ')}; evidence je doslovan isečak tog opisa, ne Sinteza/komanda završetka. Bez izmene drugih vrednosti/uslova. dialogue: taskRelation CONTINUE, priceUnit UNSPECIFIED, schedulePattern UNSPECIFIED. Nejasan zadatak razjasnite, bez rezervne kategorije.`,
    ] : []).join(' ');
}

function parseSafety(value: unknown): ParsedTurn['safety'] {
  return ['ALLOW', 'CLARIFY', 'REVIEW', 'BLOCK'].includes(String(value))
    ? String(value) as ParsedTurn['safety']
    : 'REVIEW';
}

function rejectManualOnlyFacts(parsed: any): void {
  for (const fact of Array.isArray(parsed?.facts) ? parsed.facts : []) {
    const key = typeof fact?.key === 'string' ? fact.key : '';
    if (isNeedFactV2Key(key) && !interviewFactKeySet.has(key)) {
      // Reject the entire turn before any writer, including BLOCK and legacy
      // replies; silently dropping this fact would still persist the response.
      throw new Error('AI_MANUAL_ONLY_FACT_REJECTED');
    }
  }
}

function parseLegacyOutput(parsed: any): ParsedTurn {
  rejectManualOnlyFacts(parsed);
  const safety = parseSafety(parsed?.safety);
  const assistantMessage = typeof parsed?.assistantMessage === 'string'
    ? parsed.assistantMessage.trim().slice(0, 1200)
    : '';
  if (!assistantMessage) throw new Error('ASSISTANT_MESSAGE_MISSING');
  const proposals: Array<Record<string, unknown>> = [];
  if (safety !== 'BLOCK') {
    for (const fact of Array.isArray(parsed?.facts) ? parsed.facts : []) {
      const key = typeof fact?.key === 'string' ? fact.key : '';
      const value = typeof fact?.value === 'string' ? fact.value.trim().slice(0, 2000) : '';
      const evidence = typeof fact?.evidence === 'string' ? fact.evidence.trim().slice(0, 500) : '';
      const confidence = Number(fact?.confidence);
      if (!legacyFactKeySet.has(key) || !value || !evidence || !Number.isFinite(confidence)) continue;
      proposals.push({ key, value, confidence: Math.max(0, Math.min(1, confidence)), evidence });
    }
  }
  return { safety, assistantMessage, proposals };
}

function valueMatchesType(valueType: string, value: unknown): boolean {
  if (valueType === 'TEXT' || valueType === 'ENUM' || valueType === 'TIMESTAMPTZ') return typeof value === 'string' && value.trim().length > 0;
  if (valueType === 'INTEGER') return typeof value === 'number' && Number.isInteger(value);
  if (valueType === 'BOOLEAN') return typeof value === 'boolean';
  if (valueType === 'TEXT_ARRAY') {
    return Array.isArray(value)
      && value.length <= 50
      && value.every((x) => typeof x === 'string' && x.trim().length > 0 && x.length <= 500);
  }
  if (valueType === 'OBJECT') return Boolean(value) && typeof value === 'object' && !Array.isArray(value);
  return false;
}

function locationRefValid(value: unknown): boolean {
  if (value == null) return true;
  if (!value || typeof value !== 'object' || Array.isArray(value)) return false;
  const record = value as Record<string, unknown>;
  const values = ['label', 'city', 'area'].map((key) => typeof record[key] === 'string' ? record[key].trim() : '');
  if (!values.some(Boolean)) return false;
  return (record.label ? String(record.label).length <= 240 : true)
    && (record.city ? String(record.city).length <= 160 : true)
    && (record.area ? String(record.area).length <= 160 : true);
}

function geographyValid(value: unknown): boolean {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return false;
  const geo = value as Record<string, unknown>;
  if (Object.keys(geo).some((key) => !['mode', 'start', 'end', 'waypoints', 'serviceArea', 'acceptsRemote'].includes(key))) return false;
  const mode = typeof geo.mode === 'string' ? geo.mode : '';
  if (!GEOGRAPHY_MODES.has(mode)) return false;
  if (Object.hasOwn(geo,'acceptsRemote') && (typeof geo.acceptsRemote !== 'boolean' || geo.acceptsRemote && !['STATIONARY','AREA_BASED'].includes(mode))) return false;
  const start = geo.start ?? null;
  const end = geo.end ?? null;
  const serviceArea = geo.serviceArea ?? null;
  const waypoints = geo.waypoints ?? [];
  if (!Array.isArray(waypoints) || waypoints.length > 20) return false;
  if (!locationRefValid(start) || !locationRefValid(end) || !locationRefValid(serviceArea) || !waypoints.every(locationRefValid)) return false;

  if (mode === 'REMOTE') return start == null && end == null && serviceArea == null && waypoints.length === 0;
  if (mode === 'STATIONARY') return start != null && end == null && serviceArea == null && waypoints.length === 0;
  if (mode === 'POINT_TO_POINT') return start != null && end != null && serviceArea == null && waypoints.length === 0;
  if (mode === 'MULTI_STOP') return start != null && serviceArea == null && (end != null || waypoints.length > 0);
  if (mode === 'AREA_BASED') return end == null && waypoints.length === 0 && (start != null || serviceArea != null);
  return false;
}

/** Keys and enum values only (no text the person wrote), for the log of a refused place. */
function geographyShape(raw: unknown): string {
  const keys = (v: unknown) => v && typeof v === 'object' && !Array.isArray(v) ? Object.keys(v as object).sort().join('+')
    : v === null ? 'null' : Array.isArray(v) ? 'array' : typeof v;
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return 'top=' + keys(raw);
  const r = raw as Record<string, unknown>;
  const mode = typeof r.mode === 'string' && /^[A-Z_]{2,20}$/.test(r.mode) ? r.mode : typeof r.mode;
  return ['top=' + keys(r), 'mode=' + mode, ...['start','end','serviceArea'].filter(k => k in r).map(k => k + '=' + keys(r[k])),
    ...(Array.isArray(r.waypoints) ? ['waypoints=' + r.waypoints.length] : [])].join(' ');
}

function normalizeLocationPoint(p: unknown): { city: string; area: string; label: string } | null {
  if (!p) return null;
  let city = '';
  let area = '';
  let label = '';
  let fromDetails = false;
  if (typeof p === 'string') {
    const trimmed = p.trim();
    if (!trimmed) return null;
    // A legacy string is search text, not a structured city/area assertion.
    label = trimmed;
  } else if (typeof p === 'object' && !Array.isArray(p)) {
    const rec = p as Record<string, unknown>;
    // 09.12.2026 (41ae1cb6): the model describes a place in its own words (street, number, building, landmark,
    // institution, shop, park...). Those parts are search text for the geocoder and the map confirmation, not a
    // closed schema: a whole place was refused for a `street` key. Only non-text values are refused.
    // Coordinates are never the model's to assert (the geocoder and the person's pin own them), and the
    // structured city/area/label stay text; other detail parts may be text or a house number.
    if (Object.keys(rec).some(key => /^(lat|lng|lon|latitude|longitude|coordinates?|geo|position)$/i.test(key))
      || ['city','area','label'].some(key => rec[key] != null && typeof rec[key] !== 'string')
      || Object.values(rec).some(value => value != null && typeof value !== 'string' && typeof value !== 'number')) return null;
    const text = (value: unknown) => typeof value === 'number' ? String(value) : typeof value === 'string' ? value.trim() : '';
    city = text(rec.city);
    area = text(rec.area);
    const details = Object.entries(rec).filter(([key]) => !['city','area','label','country','countryCode'].includes(key))
      .map(([, value]) => text(value)).filter(Boolean);
    label = text(rec.label) || details.join(' ');
    fromDetails = !text(rec.label) && details.length > 0;
    if (fromDetails && city) label = `${label}, ${city}`;
  } else {
    return null;
  }

  // Keep the model's structured locality only. The same label can exist in
  // several cities; the geocoder and the person's map confirmation resolve it.
  if (!label && area) label = area;
  if (!label && city) label = city;
  // A street, number or building composed from details is search text only; it never becomes the public area.
  if (!area && label && !fromDetails && label.toLowerCase() !== city.toLowerCase()) area = label;

  if (!city && !area && !label) return null;
  if ([city,area,label].some(text => /[\u0000-\u001f\u007f]/u.test(text))
    || Array.from(city).length > 160 || Array.from(area).length > 160 || Array.from(label).length > 240) return null;
  return { city, area, label };
}

/**
 * AI-6 (DEV probe 06.12.2026, Edge v244): for one place the model often sends `point` or a `points` list instead of `start`
 * (NEED_AI_GEOGRAPHY_SHAPE top=mode+point / mode+points), and "Vračar, Njegoševa", "Niš, Medijana", "u Novom Sadu" were refused.
 * The list is read only when its order says which point is which: one point is the start; for a route the first is the start,
 * the last the end and (several stops only) the rest the stops. Anything else stays refused.
 */
function unfoldPointAliases(input: Record<string, any>): Record<string, any> | null {
  // `workPoints` (09.12.2026, 41ae1cb6) is the same ordered list of places as `points`.
  const { workPoints, ...others } = input;
  const raw = workPoints !== undefined && !Object.hasOwn(input, 'points') ? { ...others, points: workPoints } : input;
  const hasPoint = Object.hasOwn(raw, 'point'), hasPoints = Object.hasOwn(raw, 'points');
  if (!hasPoint && !hasPoints) return raw;
  if (hasPoint && hasPoints || ['start','origin','from','pickup','end','destination','to','finish','dropoff','arrival','waypoints']
    .some(key => Object.hasOwn(raw, key))) return null;
  const { point, points, ...rest } = raw;
  if (hasPoint) return point && typeof point === 'object' && !Array.isArray(point) || typeof point === 'string' ? { ...rest, start: point } : null;
  if (!Array.isArray(points) || !points.length || points.length > 22) return null;
  const mode = typeof rest.mode === 'string' ? rest.mode.toUpperCase() : '';
  if (points.length === 1) return mode === 'POINT_TO_POINT' || mode === 'MULTI_STOP' ? null : { ...rest, start: points[0] };
  if (mode === 'POINT_TO_POINT' && points.length === 2) return { ...rest, start: points[0], end: points[1] };
  if (mode === 'MULTI_STOP') return { ...rest, start: points[0], waypoints: points.slice(1, -1), end: points[points.length - 1] };
  return null;
}

function normalizeAiGeographyProposal(val: unknown, mixedExecution = false): unknown {
  if (!val || typeof val !== 'object' || Array.isArray(val)) return null;
  const raw = unfoldPointAliases(val as Record<string, any>);
  if (!raw) return null;
  // Compatibility aliases may repair a wire shape, never discard an explicit
  // execution option or turn an incomplete transport into a stationary task.
  if (Object.keys(raw).some(key => !['mode','start','end','waypoints','serviceArea','origin','from','pickup',
    'city','area','label','destination','to','finish','dropoff','arrival','acceptsRemote'].includes(key))) return null;
  if (Object.hasOwn(raw,'acceptsRemote') && (!mixedExecution || typeof raw.acceptsRemote !== 'boolean')) return null;
  let mode = typeof raw.mode === 'string' ? raw.mode.toUpperCase() : '';
  if (['ROUTE', 'TRANSPORT', 'PREVOZ', 'VOZNJA', 'VOZENO', 'SELIDBA', 'MOVE'].includes(mode)) mode = 'POINT_TO_POINT';

  const rawStartInput = raw.start ?? raw.origin ?? raw.from ?? raw.pickup ?? (raw.city || raw.area || raw.label ? { city: raw.city, area: raw.area, label: raw.label } : null);
  const rawEndInput = raw.end ?? raw.destination ?? raw.to ?? raw.finish ?? raw.dropoff ?? raw.arrival;
  if (!mode && raw.mode == null) mode = rawEndInput ? 'POINT_TO_POINT' : 'STATIONARY';
  if (!GEOGRAPHY_MODES.has(mode)) return null;
  if (raw.acceptsRemote === true && !['STATIONARY','AREA_BASED'].includes(mode)) return null;
  const option = typeof raw.acceptsRemote === 'boolean' ? { acceptsRemote: raw.acceptsRemote } : {};
  const rawWaypoints = raw.waypoints ?? [];
  if (!Array.isArray(rawWaypoints) || rawWaypoints.length > 20) return null;
  if (mode === 'REMOTE') return rawStartInput != null || rawEndInput != null || raw.serviceArea != null || rawWaypoints.length
    ? null : { mode: 'REMOTE', ...option };

  const start = normalizeLocationPoint(rawStartInput);
  const end = normalizeLocationPoint(rawEndInput);
  const serviceArea = normalizeLocationPoint(raw.serviceArea);
  if (rawStartInput != null && !start || rawEndInput != null && !end || raw.serviceArea != null && !serviceArea) return null;
  const waypoints = rawWaypoints.map((w: unknown) => normalizeLocationPoint(w));
  if (waypoints.some(w => !w)) return null;

  switch (mode) {
    case 'STATIONARY': return start && !end && !serviceArea && !waypoints.length ? { mode, start, ...option } : null;
    case 'POINT_TO_POINT': return start && end && !serviceArea && !waypoints.length ? { mode, start, end, ...option } : null;
    case 'MULTI_STOP': return start && !serviceArea && (end || waypoints.length)
      ? { mode, start, ...(end ? { end } : {}), ...(waypoints.length ? { waypoints } : {}), ...option } : null;
    case 'AREA_BASED': return !end && !waypoints.length && (start || serviceArea)
      ? { mode, ...(start ? { start } : {}), ...(serviceArea ? { serviceArea } : {}), ...option } : null;
    default: return null;
  }
}

function valueMatchesContract(key: string, value: unknown): boolean {
  if (!isNeedFactV2Key(key)) return false;
  const definition = NEED_FACT_V2_DEFINITIONS[key];
  if (!valueMatchesType(definition.valueType, value)) return false;

  if (key === 'need.title') return (value as string).trim().length <= 140;
  if (key === 'need.description') return (value as string).trim().length <= 6000;
  if (key === 'need.category') return (value as string).trim().length <= 120;
  if (key === 'need.price_mode') return PRICE_MODES.has(String(value));
  // Without this the ENUM falls through to `return true`, the model's word travels all the way to
  // the server, and the person sees V2_PRICE_BASIS_INVALID instead of the AI correcting itself.
  if (key === 'need.price_basis') return PRICE_BASES.has(String(value));
  if (key === 'need.price_rsd') return Number(value) >= 1 && Number(value) <= 100000000;
  if (key === 'need.schedule_kind') return SCHEDULE_KINDS.has(String(value));
  if (key === 'need.people_needed') return Number(value) >= 1 && Number(value) <= 50;
  if (key === 'need.minimum_experience_years') return Number(value) >= 0 && Number(value) <= 60;
  if (key === 'need.exact_address') return (value as string).trim().length <= 1000;
  if (key === 'need.access_notes') return (value as string).trim().length <= 2000;
  if (key === 'need.task_geography') return geographyValid(value);
  if (key === 'need.handoff') return decodeServiceHandoff(value) !== null;
  if (key === 'need.response_deadline') return decodeTaskApplicationDeadlineFact(value) !== null;
  return true;
}

function parseV2Output(parsed: any, maxProposals = 12, mixedExecution = false): ParsedTurn {
  rejectManualOnlyFacts(parsed);
  if (!exact(parsed, ['safety', 'assistantMessage', 'facts', 'dialogue']) || !['ALLOW', 'CLARIFY', 'REVIEW', 'BLOCK'].includes(parsed.safety) ||
    !Array.isArray(parsed.facts) || parsed.facts.length > maxProposals) {
    // Distinguish contract failures without logging user text or provider data.
    console.info('NEED_AI_OUTPUT_GATE', 'ROOT_SHAPE',
      'rootExact', exact(parsed, ['safety', 'assistantMessage', 'facts', 'dialogue']),
      'safetyValid', ['ALLOW', 'CLARIFY', 'REVIEW', 'BLOCK'].includes(parsed.safety),
      'factCount', Array.isArray(parsed.facts) ? parsed.facts.length : -1);
    throw new Error('AI_V2_OUTPUT_INVALID');
  }
  if (!exact(parsed.dialogue, Object.keys(DIALOGUE_VALUES)) && !exact(parsed.dialogue, [...Object.keys(DIALOGUE_VALUES), 'scheduleLimits'])) {
    console.info('NEED_AI_OUTPUT_GATE', 'DIALOGUE_SHAPE');
    throw new Error('AI_V2_OUTPUT_INVALID');
  }
  const dialogue = { ...parsed.dialogue, questionKey: parsed.dialogue.questionKey === 'NONE' ? '' : parsed.dialogue.questionKey };
  if (Object.entries(DIALOGUE_VALUES).some(([key, values]) => !values.includes(dialogue[key]))
    || (Object.hasOwn(dialogue, 'scheduleLimits') && !SCHEDULE_LIMITS.includes(dialogue.scheduleLimits))) {
    console.info('NEED_AI_OUTPUT_GATE', 'DIALOGUE_ENUM');
    throw new Error('AI_V2_OUTPUT_INVALID');
  }
  // Metadata can be inconsistent even when typed facts are valid. Correct the
  // non-authoritative hint; never alter or fabricate a provider fact.
  if (dialogue.next === 'ASK' && !dialogue.questionKey) {
    console.info('NEED_AI_OUTPUT_GATE', 'ASK_KEY_REPAIRED');
    dialogue.next = 'ANSWER';
  } else if (dialogue.next !== 'ASK' && dialogue.questionKey) {
    console.info('NEED_AI_OUTPUT_GATE', 'NON_ASK_KEY_REPAIRED');
    dialogue.questionKey = '';
  }
  const safety = parseSafety(parsed?.safety);
  const assistantMessage = typeof parsed?.assistantMessage === 'string'
    ? parsed.assistantMessage.trim()
    : '';
  if (!assistantMessage || assistantMessage.length > 1200 || safety === 'BLOCK' && parsed.facts.length) throw new Error('ASSISTANT_MESSAGE_INVALID');
  const proposals: Array<Record<string, unknown>> = [];
  let geographyRejected = false;
  let scheduleRejected = false;
  const scheduleKeys = ['need.schedule_kind', 'need.starts_at', 'need.ends_at'];
  if (safety !== 'BLOCK') {
    const seen = new Set<string>();
    for (const fact of Array.isArray(parsed?.facts) ? parsed.facts : []) {
      const key = typeof fact?.key === 'string' ? fact.key : '';
      if (!exact(fact, ['key', 'valueJson', 'displayValue', 'evidence', 'confidence']) ||
        !interviewFactKeySet.has(key) || seen.has(key) || typeof fact.valueJson !== 'string') throw new Error('AI_V2_FACT_INVALID');
      let value: unknown;
      try { value = JSON.parse(fact.valueJson); } catch {
        if (key === 'need.task_geography') geographyRejected = true;
        if (scheduleKeys.includes(key)) scheduleRejected = true;
        continue;
      }
      const rawGeography = key === 'need.task_geography' ? value : undefined;
      if (key === 'need.task_geography') {
        value = normalizeAiGeographyProposal(value, mixedExecution);
      }
      if (!valueMatchesContract(key, value)) {
        if (key === 'need.task_geography') geographyRejected = true;
        if (scheduleKeys.includes(key)) scheduleRejected = true;
        console.warn('NEED_AI_OUTPUT_GATE_FACT_SKIPPED', key);
        // WI-30 (DEV probe 06.12.2026: 13 rejected places in ~115 turns). The SHAPE only, never a place name: which keys and
        // which mode the model sent, so the next probe shows why a plain "Novi Beograd" was refused.
        if (key === 'need.task_geography') console.warn('NEED_AI_GEOGRAPHY_SHAPE', geographyShape(rawGeography));
        continue;
      }
      const displayValue = typeof fact?.displayValue === 'string' ? fact.displayValue.trim() : '';
      if (key === 'need.category' && !humanServiceLabel(value)) {
        // A catalog UUID or technical key is never the owner's service label.
        // Keep the model's human display label when it has one; otherwise drop
        // only this fact so the interview asks for the work in plain words.
        const label = humanServiceLabel(displayValue);
        if (!label) { console.warn('NEED_AI_OUTPUT_GATE_FACT_SKIPPED', key); continue; }
        console.info('NEED_AI_OUTPUT_GATE', 'CATEGORY_TECHNICAL_ID_REPAIRED');
        value = label;
      }
      const evidence = typeof fact?.evidence === 'string' ? fact.evidence.trim() : '';
      const confidence = fact?.confidence;
      if (!displayValue || displayValue.length > 1000 || !evidence || evidence.length > 500 ||
        typeof confidence !== 'number' || !Number.isFinite(confidence) || confidence < 0 || confidence > 1) {
        console.info('NEED_AI_OUTPUT_GATE', 'FACT_ATTRIBUTES');
        throw new Error('AI_V2_FACT_INVALID');
      }
      seen.add(key);
      proposals.push({
        key,
        value,
        // This typed key is always whole RSD. Presentation text cannot change
        // its amount or currency; the intent guard still requires RSD consent.
        displayValue: key === 'need.price_rsd' ? `${value} RSD`
          : key === 'need.price_basis' && value === 'HOURLY' ? 'Po osobi po satu' : displayValue,
        confidence: Math.max(0, Math.min(1, confidence)),
        evidence,
      });
    }
  }
  // A missing model fact can mean withdrawal; a rejected fact cannot. Reject the whole coupled
  // schedule change before KEEP/REPLACE settlement, while retaining independent valid proposals.
  // Withhold synthesized public copy too: it can repeat the rejected date.
  if (scheduleRejected) {
    return { safety: safety === 'REVIEW' ? 'REVIEW' : 'CLARIFY',
      assistantMessage: safety === 'REVIEW' ? assistantMessage : 'Nisam mogao pouzdano da zabeležim termin. Koji Vam termin odgovara?',
      proposals: proposals.filter(p => ![...scheduleKeys, 'need.title', 'need.description'].includes(String(p.key))),
      dialogue: { ...dialogue, scheduleLimits: 'KEEP', schedulePattern: 'UNSPECIFIED',
        ...(safety === 'REVIEW' ? {} : { next: 'CLARIFY', questionKey: '' }) },
      ...(geographyRejected ? { geographyRejected: true } : {}) };
  }
  return { safety: geographyRejected && safety === 'ALLOW' ? 'CLARIFY' : safety, assistantMessage, proposals, dialogue,
    ...(geographyRejected ? { geographyRejected: true } : {}) };
}

function rejectedGeographyReply(turn: ParsedTurn): { assistantMessage: string; next: 'ASK' | 'ACK'; questionKey: string } {
  // The model may have prefixed a useful question with an unverified claim
  // ("Location saved. Which street?"). Keep only its own safe question.
  const question = turn.dialogue?.next === 'ASK' && turn.dialogue.questionKey === 'need.task_geography'
    ? clarificationQuestion(turn.assistantMessage) : null;
  // WI-30 (DEV probe 06.12.2026): a place that could not be matched is asked again as ONE real question, never left as a
  // statement the person cannot answer ("Banovo brdo" alone came back as "nisam mogao pouzdano da povežem").
  // No fixed question that ignores what the person already said: the place could not be read, so say so and offer the map.
  return { assistantMessage: question ?? 'Nisam uspeo da zabeležim to mesto. Možete ga označiti na mapi ili ga opisati malo drugačije.',
    next: 'ASK', questionKey: 'need.task_geography' };
}

async function callGemini(
  key: string,
  model: string,
  schemaVersion: FactSchemaVersion,
  history: any[],
  activeFacts: any[],
  text: string,
  timeContext: ServerTimeContext,
  signal?: AbortSignal,
  onText?: (delta: string) => void,
  onUsage?: (usage: GeminiUsage) => void,
  locationContext?: LocationContext,
  imageBase64?: string,
  imageMime?: string,
  clarificationHint?: { ambiguityPrompt?: string; service?: string } | null,
  maxProposals = 12,
  singlePass?: { catalog: any; onDecisions: (decisions: any[]) => void },
  prepared?: { current: PreparedInput | null; admit: (request: Record<string, unknown>) => Promise<PreparedInput> },
  mixedExecution = false,
  onTextComplete?: () => void,
  placeState: NeedPlaceState | null = null,
  priorClassification: NeedPriorClassification | null = null,
) {
  const parseOutput = async (value: any) => {
    const intentDecision = takeConversationIntent(value, text);
    value = guardInterviewIntentOutput(intentDecision.output, intentDecision, 'NEED');
    if (singlePass) {
      const extracted = takeSinglePassTaxonomy(value,singlePass.catalog);
      value = extracted.output;
      singlePass.onDecisions(extracted.decisions);
    }
    const parseFacts=(output:any)=>parseV2Output(output,maxProposals,mixedExecution);
    const parsedTurn=locationContext ? parseLocationOutput(value,locationContext,parseFacts) : parseFacts(value);
    const intentAllowsChanges = intentAllowsDomain(intentDecision, 'NEED') && ['ALLOW', 'CLARIFY'].includes(parsedTurn.safety);
    // An opposite/ambiguous intention cannot become a price retraction, map
    // confirmation, category proposal or task fact through a downstream guard.
    if (!intentAllowsChanges) return { ...parsedTurn, intentDecision, intentAllowsChanges };
    if (mixedExecution) {
      const prior = activeFacts.find(f => f.fact_key==='need.task_geography' && f.status!=='UNKNOWN')?.fact_value;
      const proposed = parsedTurn.proposals.find(p => p.key==='need.task_geography');
      const next = proposed?.value as Record<string,unknown> | undefined;
      if (proposed && next && prior?.acceptsRemote===true && ['STATIONARY','AREA_BASED'].includes(String(next.mode))
        && !Object.hasOwn(next,'acceptsRemote')) proposed.value = {...next, acceptsRemote:true};
    }
    const previousMessage = history[history.length - 1];
    const pendingDeadlineQuestion = applicationDeadlineEnabled() && previousMessage?.role === 'ASSISTANT'
      && typeof previousMessage.body === 'string' && previousMessage.body.includes('?')
      && /prijav|ponud|пријав|понуд/iu.test(previousMessage.body)
      && /(?:do kada|do kog|kad|datum|sat|rok|vreme|до када|до ког|кад|датум|сат|рок|време)/iu.test(previousMessage.body);
    // Classification is validated later against these guarded facts and the
    // same complete catalog. No tool loop or second model can alter the answer.
    // Public title/description never carry a contact or exact house number,
    // whatever the model wrote; the reply says once what was left out.
    let guarded = guardConversationTurn(parsedTurn,text,history,activeFacts,timeContext,locationContext,pendingDeadlineQuestion,placeState);
    if (parsedTurn.geographyRejected && ['ALLOW','CLARIFY'].includes(guarded.safety)) {
      // Keep independent facts and the prior coherent location. Do not treat a
      // rejected model topology as confirmation of the previous execution mode.
      const priorGeography = activeFacts.some(f => f.fact_key === 'need.task_geography' && f.status !== 'UNKNOWN');
      const coupled = ['need.exact_address','need.access_notes','need.handoff',
        ...(priorGeography ? ['need.task_country_code','need.title','need.description','need.category'] : [])];
      const locationReply = rejectedGeographyReply(parsedTurn);
      guarded = { ...guarded, geographyRejected: true, safety: 'CLARIFY',
        proposals: guarded.proposals.filter(p => !coupled.includes(String(p.key))),
        stepChecked: undefined, nextStep: undefined,
        assistantMessage: locationReply.assistantMessage,
        dialogue: guarded.dialogue ? { ...guarded.dialogue, next: locationReply.next,
          questionKey: locationReply.questionKey } : undefined };
    }
    // Normal turns already carry the exact settled schedule used for readiness. Early returns can only settle their surviving facts.
    if (!guarded.scheduleSettled) guarded = settleSchedule(guarded, guarded.proposals, activeFacts, timeContext, placeState);
    const scrubbed = scrubPublicTaskProposals(guarded);
    guarded = scrubbed.removed.length ? { ...scrubbed.turn, stepChecked: undefined, nextStep: undefined } : scrubbed.turn;
    // R45b: a corrected public place must not leave the private lookup text naming the rejected place.
    if (!guarded.geographyRejected && ['ALLOW','CLARIFY'].includes(guarded.safety) && guarded.proposals.length < maxProposals) {
      const realigned = staleExactAddressRealignment(guarded.proposals, activeFacts);
      if (realigned) guarded = { ...guarded, proposals: [...guarded.proposals, realigned], stepChecked: undefined, nextStep: undefined };
    }
    return { ...guarded, intentDecision, intentAllowsChanges };
  };
  let payloadBody: string;
  if (prepared?.current) {
    // An ID-only restart must not rebuild prompts, schemas, cache handles or
    // the server clock. Only the exact owned, dispatched snapshot is sent.
    const saved = await prepared.admit(prepared.current.snapshot.input.providerRequest);
    payloadBody = JSON.stringify(saved.snapshot.input.providerRequest);
  } else {
  const contents = history.slice(-30).map((row) => ({
    role: row.role === 'ASSISTANT' ? 'model' : 'user',
    parts: [{ text: String(row.body ?? '').slice(0, 4000) }],
  }));
  const userParts: any[] = [{ text: text || 'Ovo je fotografija zadatka. Molim Vas analizirajte sliku i predložite opis ili detalje zadatka.' }];
  if (imageBase64 && imageMime) userParts.push({ inlineData: { mimeType: imageMime, data: imageBase64 } });
  contents.push({ role: 'user', parts: userParts });
  // Stable rules precede private per-turn data. This permits provider prefix
  // caching without sharing application context or trusting stale catalog data.
  const instruction = schemaVersion === NEED_FACT_SCHEMA_V2 ? v2Instruction(activeFacts, timeContext, false, false, mixedExecution) : legacyInstruction(activeFacts, timeContext);
  const stableParts = [{ text: instruction }, { text: serviceExecutionInstruction('NEED_SERVICE', mixedExecution) }];
  const runtimeParts = [
    ...(schemaVersion === NEED_FACT_SCHEMA_V2 ? [{text:needRuntimeContext(activeFacts,timeContext)},{text:needProcessState(activeFacts,timeContext,placeState)},
      {text:needFinishContext(activeFacts,taskFinishOnly(text) && !locationContext)}].filter(part=>part.text) : []),
    ...(clarificationHint?.ambiguityPrompt ? [{
      text: `Ranije je nedostajalo razjašnjenje: „${clarificationHint.ambiguityPrompt}“. Najpre proveri da li ga je korisnik već dao u ovoj poruci. Pitaj samo ako ta poslovna činjenica još nedostaje.`,
    }] : []),
    ...(locationContext ? [{ text: locationInstruction(locationContext) }] : []),
    // Request-local: exact unchanged identity can be rebound by the server;
    // semantic decisions and actual corrections still belong to the provider.
    ...(singlePass && schemaVersion === NEED_FACT_SCHEMA_V2 ? [{ text: needClassificationReminder(
      activeFacts.find((f: any) => f.fact_key === 'need.category' && f.status !== 'UNKNOWN')?.fact_value,
      taskTaxonomyMode(activeFacts.find((f: any) => f.fact_key === 'need.task_geography' && f.status !== 'UNKNOWN')?.fact_value),
      singlePass.catalog, !clarificationHint?.ambiguityPrompt, priorClassification) }]
      .filter(part => part.text) : []),
  ];
  // Stable system instruction is 100% invariant across turns to maximize Google TPU prefix caching.
  const stableSystemParts = [
    ...stableParts,
    ...(singlePass ? [{text:singlePassTaxonomyInstruction(singlePass.catalog,'NEED_SERVICE',mixedExecution)}] : []),
  ];
  const factSchema = schemaVersion === NEED_FACT_SCHEMA_V2
    ? (locationContext ? locationProviderSchema(v2ProviderSchema(maxProposals,mixedExecution)) : v2ProviderSchema(maxProposals,mixedExecution))
    : legacyProviderSchema();
  const responseSchema = singlePass ? withSinglePassTaxonomySchema(factSchema,singlePass.catalog) : factSchema;
  // Cache only role-wide instructions and the versioned catalog. User history,
  // facts, location and time remain request-local and are never stored in cache.
  // Keep disabled until the matching R06 cache-reference migration is applied.
  const geminiContextCacheEnabled = Deno.env.get('USKOCI_GEMINI_CONTEXT_CACHE_ENABLED') === 'true';
  const cachedContent = geminiContextCacheEnabled && singlePass?.catalog ? await getOrCreateGeminiContextCache({
    geminiApiKey: key, model, purpose: 'NEED_SERVICE',
    catalogVersion: singlePass.catalog.catalogVersion,
    catalogFingerprint: singlePass.catalog.catalogFingerprint,
    systemInstructionParts: stableSystemParts, signal,
  }) : null;

  const augmentedContents = [
    ...(runtimeParts.length ? [{
      role: 'user',
      parts: [{ text: `[KONTEKST TRENUTNOG ZADATKA I VREMENA]:\n${runtimeParts.map(p => p.text).join('\n')}` }],
    }, {
      role: 'model',
      parts: [{ text: 'Interni kontekst zadatka primljen; nije poruka korisnika.' }],
    }] : []),
    ...contents,
  ];

payloadBody = JSON.stringify({
      ...(cachedContent ? { cachedContent } : { systemInstruction: { parts: stableSystemParts } }),
      contents: augmentedContents,
      generationConfig: {
        temperature: 0.7,
        maxOutputTokens: AI_TEST_LIMITS.llmMaxOutputTokens,
        responseMimeType: 'application/json',
        responseSchema: experimentalGeminiResponseSchema(responseSchema, name => Deno.env.get(name)),
        thinkingConfig: {
          thinkingBudget: 0,
        },
      },
    });
  if (prepared) {
    // The first invocation persists this exact body before dispatch. A new
    // process uses its saved body, not a newly assembled prompt or cache handle.
    const saved = await prepared.admit(JSON.parse(geminiRequestBody(payloadBody)));
    payloadBody = JSON.stringify(saved.snapshot.input.providerRequest);
  }
  }
  if (new TextEncoder().encode(payloadBody).byteLength > AI_TEST_LIMITS.llmRequestBytes) throw new Error('AI_CONTEXT_TOO_LARGE');
  if (onText) {
    const raw = await measureAiPhase('PROVIDER', () => streamGeminiTask({
      url: `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:streamGenerateContent?alt=sse`,
      key, body: payloadBody, signal, purpose: 'NEED', onText: onText ?? (() => {}), projectUrl: Deno.env.get('SUPABASE_URL'), onTextComplete, onUsage,
      onUsageDetails: details => recordGeminiUsage('NEED', model, 'SSE', details), timeoutMs: 30000,
    }));
    return parseOutput(JSON.parse(raw));
  }
  const wire = geminiProviderWireBody(payloadBody, Deno.env.get('SUPABASE_URL'));
  console.info('AI_WIRE_SCHEMA_MODE', 'NEED', wire.mode);
  const providerResponse = await boundedJson(
    `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`,
    { method: 'POST', headers: { 'x-goog-api-key': key, 'Content-Type': 'application/json' }, body: wire.body },
    131072, 30000, signal, false,
  );
  if (!providerResponse.ok) {
    console.error('GEMINI_GENERATE_FAILED', providerResponse.status);
    if (providerResponse.status === 402) throw new GeminiCreditsUnavailableError();
    throw new Error('PROVIDER_HTTP_FAILED');
  }
  const payload = providerResponse.data;
  // The non-streaming path reports the same counts on the single response body.
  const usageDetails = decodeGeminiUsage(payload?.usageMetadata);
  recordGeminiUsage('NEED', model, 'GENERATE', usageDetails);
  if (onUsage && usageDetails.usage) { try { onUsage(usageDetails.usage); } catch { /* accounting never breaks delivery */ } }
  if (payload?.promptFeedback?.blockReason) throw new GeminiSafetyBlockedError(payload.promptFeedback.blockReason);
  for (const candidate of payload?.candidates ?? []) {
    if (['SAFETY', 'BLOCKLIST', 'PROHIBITED_CONTENT', 'SPII', 'RECITATION'].includes(candidate?.finishReason))
      throw new GeminiSafetyBlockedError(candidate.finishReason);
    if (candidate?.safetyRatings?.some((rating: any) => rating?.blocked === true)) throw new GeminiSafetyBlockedError('SAFETY');
  }
  const raw = geminiText(payload);
  if (!raw) throw new Error('PROVIDER_OUTPUT_MISSING');
  const parsed = JSON.parse(raw);
  return schemaVersion === NEED_FACT_SCHEMA_V2 ? parseOutput(parsed) : parseLegacyOutput(parsed);
}

function taskFinishOnly(input: string): boolean {
  const normalized = input.normalize('NFKC').toLowerCase().trim().replace(/[.!?,…]+/g, ' ').replace(/\s+/g, ' ').trim();
  // Thanks is natural conversation framing, not a second command or a correction.
  // Remove only a complete, bounded greeting/farewell; exact finish intents remain
  // anchored so "to je to, ali promenite..." reaches the normal interview.
  const utterance = normalized.replace(/^(?:hvala(?: vam)?|хвала(?: вам)?)\s+/u, '')
    .replace(/\s+(?:hvala(?: vam)?|хвала(?: вам)?)$/u, '');
  return /^(?:to je to|to je sve|gotovo|gotovo to je sve|objavi|objavi zadatak|sačuvaj|sacuvaj|то је то|то је све|готово|објави|објави задатак|сачувај)$/.test(utterance);
}

// Explicit task publication stays outside map confirmation. This is a publication
// guard, not a vocabulary for recognizing natural affirmative replies.
function explicitPublicationOnly(input: string): boolean {
  return /^(?:objavi(?: zadatak)?|објави(?: задатак)?|sačuvaj zadatak|sacuvaj zadatak|сачувај задатак)[.!?,…\s]*$/i.test(input.trim());
}

function sameFactValue(left: unknown, right: unknown): boolean {
  // Object key order is immaterial; array order and exact typed values are not.
  const ordered = (value: any): any => Array.isArray(value) ? value.map(ordered)
    : object(value) ? Object.fromEntries(Object.keys(value).sort().map(key => [key, ordered(value[key])])) : value;
  return JSON.stringify(ordered(left)) === JSON.stringify(ordered(right));
}

function cleanLocationPoint(p: any) {
  if (!p || typeof p !== 'object' || Array.isArray(p)) return p;
  const cleaned: Record<string, string> = {};
  if (typeof p.city === 'string' && p.city.trim()) cleaned.city = p.city.trim();
  if (typeof p.area === 'string' && p.area.trim()) cleaned.area = p.area.trim();
  if (typeof p.label === 'string' && p.label.trim()) cleaned.label = p.label.trim();
  return Object.keys(cleaned).length ? cleaned : null;
}

function cleanGeography(geo: any) {
  if (!geo || typeof geo !== 'object' || Array.isArray(geo)) return geo;
  const res: Record<string, any> = { mode: geo.mode };
  if (typeof geo.acceptsRemote==='boolean') res.acceptsRemote=geo.acceptsRemote;
  if (geo.start) res.start = cleanLocationPoint(geo.start);
  if (geo.end) res.end = cleanLocationPoint(geo.end);
  if (geo.serviceArea) res.serviceArea = cleanLocationPoint(geo.serviceArea);
  if (Array.isArray(geo.waypoints)) res.waypoints = geo.waypoints.map(cleanLocationPoint).filter(Boolean);
  return res;
}

function needTurnPersistenceProposals(turn: ParsedTurn): Array<Record<string, unknown>> {
  const mapped = turn.proposals.map(p => {
    if (p.key === 'need.task_geography' && p.value && typeof p.value === 'object') {
      return { ...p, value: cleanGeography(p.value) };
    }
    return p;
  });
  const proposals = turn.scheduleBoundsCleared && ['ALLOW', 'CLARIFY'].includes(turn.safety)
    && mapped.some(p => p.key === 'need.schedule_kind') ? [{ action: 'CLEAR_SCHEDULE_BOUNDS' }, ...mapped] : mapped;
  if (!turn.priceRetraction) return proposals;
  if (!['CLARIFY', 'REVIEW'].includes(turn.safety) || proposals.some(p =>
    ['need.price_mode', 'need.price_rsd', 'need.price_basis'].includes(String(p.key)))) {
    throw new Error('AI_PRICE_RETRACTION_CONFLICT');
  }
  return [{ action: 'INVALIDATE_PRICE', reason: turn.priceRetraction }, ...proposals];
}

const RELATIVE_KINDS = new Set(['TODAY_FLEXIBLE', 'TOMORROW_FLEXIBLE', 'WEEK_FLEXIBLE']);
const shortDate = (localDate: string) => { const [, m, d] = localDate.split('-'); return `${Number(d)}.${Number(m)}.`; };
const dayAfter = (localDate: string, days: number) => new Date(Date.parse(localDate + 'T12:00:00Z') + days * 86400000).toISOString().slice(0, 10);

// One calendar window for the validator and the writer. Date arithmetic uses the
// Belgrade civil calendar, including the real offset at each midnight.
function relativeScheduleWindow(kind: string, time: ServerTimeContext) {
  const today = time.localDate;
  const weekStart = dayAfter(today, -((new Date(today + 'T12:00:00Z').getUTCDay() + 6) % 7));
  if (kind === 'TODAY_FLEXIBLE') return { start: null, lower: serbiaMidnight(today), end: serbiaMidnight(dayAfter(today, 1)), label: `Danas (${shortDate(today)})` };
  if (kind === 'TOMORROW_FLEXIBLE') {
    const start = serbiaMidnight(dayAfter(today, 1));
    return { start, lower: start, end: serbiaMidnight(dayAfter(today, 2)), label: `Sutra (${shortDate(dayAfter(today, 1))})` };
  }
  if (kind === 'WEEK_FLEXIBLE') return { start: null, lower: serbiaMidnight(weekStart), end: time.nextCalendarWeek?.startsAt ?? null,
    label: time.nextCalendarWeek ? `Ove nedelje (do ${shortDate(dayAfter(time.nextCalendarWeek.startsAt.slice(0, 10), -1))})` : '' };
  return null;
}
// An absolute FLEXIBLE proposal is also a valid reading of a relative day
// when its typed bounds agree with that day. In particular "prekosutra" has
// no dedicated relative enum. This is a calendar consistency check, not a
// decision about whether a job is an appointment or a deadline.
function relativeDateKindMatches(kind: unknown, expectedKind: string | null, date: string, proposals: Array<Record<string, unknown>>): boolean {
  if (kind === 'FIXED_WINDOW' || (expectedKind !== null && kind === expectedKind)) return true;
  if (kind !== 'FLEXIBLE') return false;
  const lower = serbiaMidnight(date), upper = serbiaMidnight(dayAfter(date, 1));
  if (!lower || !upper) return false;
  const lo = Date.parse(lower), hi = Date.parse(upper);
  const bounds = proposals.filter(p => p.key === 'need.starts_at' || p.key === 'need.ends_at');
  return bounds.length > 0 && bounds.every(p => {
    if (!validTimestamp(p.value)) return false;
    const at = Date.parse(p.value);
    return p.key === 'need.starts_at' ? at >= lo && at < hi : at > lo && at <= hi;
  });
}
function relativeScheduleConflict(proposals: Array<Record<string, unknown>>, time: ServerTimeContext): boolean {
  const kind = String(proposals.find(p => p.key === 'need.schedule_kind')?.value);
  const window = relativeScheduleWindow(kind, time);
  if (!window) return false;
  if (!window.lower || !window.end) return true;
  const lo = Date.parse(window.lower), hi = Date.parse(window.end);
  return proposals.some(p => {
    if (p.key !== 'need.starts_at' && p.key !== 'need.ends_at') return false;
    if (!validTimestamp(p.value)) return true;
    const at = Date.parse(p.value);
    return p.key === 'need.starts_at' ? at < lo || at >= hi : at <= lo || at > hi;
  });
}
function rejectRelativeSchedule(turn: ParsedTurn): ParsedTurn {
  return { ...turn, safety: turn.safety === 'REVIEW' ? 'REVIEW' : 'CLARIFY',
    proposals: turn.proposals.filter(p => !['need.schedule_kind','need.starts_at','need.ends_at','need.title','need.description'].includes(String(p.key))),
    scheduleBoundsCleared: undefined, stepChecked: undefined, nextStep: undefined,
    ...(turn.safety === 'REVIEW' ? {} : {
      dialogue: turn.dialogue ? { ...turn.dialogue, next: 'CLARIFY', questionKey: '', scheduleLimits: 'KEEP', schedulePattern: 'UNSPECIFIED' } : undefined,
      assistantMessage: 'Nisam siguran koji termin ste mislili. Možete li da navedete dan ili period koji Vam odgovara?'
    }) };
}

// Owner, 06.12.2026: "sutra" means the day the person meant, not the day after a later publish, and a schedule changed to flexible
// or "po dogovoru" keeps no stale bound. Runs after every time guard has accepted the turn. A relative kind (today / tomorrow /
// this week) is stored as FLEXIBLE with the actual calendar bounds of that day or week; a bound the model set inside that window is
// kept. Known bounds this turn does not set again are cleared (server action) when the schedule kind changes, or when the model
// reads the message as an intentional withdrawal of a time limit (dialogue.scheduleLimits REPLACE: "rok mi više nije bitan",
// "dogovorićemo se") even if the kind stays FLEXIBLE. A message that merely does not repeat a known bound (KEEP) clears nothing.
// `stated` contains the admitted facts before equal-value deduplication: a bound restated with the same value is sent again,
// so the clear never removes a bound the person kept. The caller must not supply raw rejected proposals. The clear needs the AI-7 writer, which comes with the AI-7
// context: without placeState nothing is cleared (old behaviour).
function settleSchedule(turn: ParsedTurn, stated: Array<Record<string, unknown>>, activeFacts: any[], time: ServerTimeContext, placeState: NeedPlaceState | null): ParsedTurn {
  if (turn.scheduleSettled || !['ALLOW', 'CLARIFY'].includes(turn.safety)) return turn;
  const active = (key: string) => activeFacts.find(f => f.fact_key === key && f.status !== 'UNKNOWN')?.fact_value;
  const restated = (key: string) => stated.find(p => p.key === key && active(key) !== undefined && sameFactValue(p.value, active(key)));
  const replace = turn.dialogue?.scheduleLimits === 'REPLACE';
  const restatedKind = replace && !turn.proposals.some(p => p.key === 'need.schedule_kind') ? restated('need.schedule_kind') : undefined;
  let proposals = restatedKind ? [...turn.proposals, restatedKind] : turn.proposals;
  const kindAt = proposals.findIndex(p => p.key === 'need.schedule_kind');
  if (kindAt < 0) return turn;
  const kind = String(proposals[kindAt].value);
  let pinned = false;
  if (RELATIVE_KINDS.has(kind)) {
    const window = relativeScheduleWindow(kind, time);
    // Equal-value deduplication is not evidence that a bound was withdrawn.
    const explicit = (key: string) => proposals.find(p => p.key === key) ?? stated.find(p => p.key === key);
    const statedBounds = ['need.starts_at','need.ends_at'].flatMap(key => {
      const proposal = explicit(key);
      return proposal ? [proposal] : [];
    });
    if (!window?.end || relativeScheduleConflict([proposals[kindAt], ...statedBounds], time)) return rejectRelativeSchedule(turn);
    if (window.end) {
      const start = (explicit('need.starts_at')?.value as string | undefined) ?? window.start;
      const end = (explicit('need.ends_at')?.value as string | undefined) ?? window.end;
      if (start && Date.parse(end) <= Date.parse(start)) return rejectRelativeSchedule(turn);
      const evidence = String(proposals[kindAt].evidence ?? '');
      const bound = (key: string, value: string, display: string) => {
        const source = explicit(key);
        return { ...source, key, value, displayValue: display, evidence: source?.evidence ?? evidence, confidence: source?.confidence ?? 0.9 };
      };
      const localOf = (value: string) => serbiaTimeParts(new Date(value));
      proposals = proposals.filter(p => !['need.starts_at', 'need.ends_at'].includes(String(p.key)))
        .map(p => p.key === 'need.schedule_kind' ? { ...p, value: 'FLEXIBLE', displayValue: window.label } : p);
      if (start) {
        const s = localOf(start);
        proposals.push(bound('need.starts_at', start, s.localTime === '00:00:00' ? `Od ${shortDate(s.localDate)}` : `Od ${shortDate(s.localDate)} u ${s.localTime.slice(0, 5)}`));
      }
      const e = localOf(end);
      proposals.push(bound('need.ends_at', end, e.localTime === '00:00:00'
        ? `Do kraja ${shortDate(dayAfter(e.localDate, -1))}` : `Do ${shortDate(e.localDate)} u ${e.localTime.slice(0, 5)}`));
      pinned = true;
    }
  }
  const newKind = String(proposals.find(p => p.key === 'need.schedule_kind')?.value);
  const changed = pinned || replace || active('need.schedule_kind') !== newKind;
  // A bound the model restated unchanged still applies: send it again so the clear keeps it.
  const kept = ['need.starts_at', 'need.ends_at'].flatMap(key => proposals.some(p => p.key === key) ? [] : [restated(key)].filter(Boolean)) as Array<Record<string, unknown>>;
  const withKept = [...proposals, ...kept];
  const staleBound = ['need.starts_at', 'need.ends_at'].some(key => active(key) !== undefined && !withKept.some(p => p.key === key));
  if (placeState && changed && staleBound) return { ...turn, proposals: withKept, scheduleBoundsCleared: true };
  // Without a clear, a kind only restated for it is not sent again.
  return restatedKind && !pinned ? turn : { ...turn, proposals };
}

// Apply the same admitted delta for validation, readiness and persistence. Keep equal values available only for intentional replacement.
function settleAdmittedSchedule(turn: ParsedTurn, activeFacts: any[], time: ServerTimeContext, placeState: NeedPlaceState | null): ParsedTurn {
  if (turn.scheduleSettled) return turn;
  const distinct = turn.proposals.filter(proposal => !activeFacts.some(fact =>
    fact.fact_key === proposal.key && fact.status !== 'UNKNOWN' && sameFactValue(fact.fact_value, proposal.value)));
  return { ...settleSchedule({ ...turn, proposals: distinct }, turn.proposals, activeFacts, time, placeState), scheduleSettled: true };
}

// Mirror the schedule writer: the clear action removes both old bounds before this turn writes the retained/new bounds.
function effectiveNeedFacts(activeFacts: any[], turn: ParsedTurn): Map<string, unknown> {
  const facts = new Map<string, unknown>(activeFacts.filter(f => f.status !== 'UNKNOWN').map(f => [f.fact_key, f.fact_value]));
  if (turn.scheduleBoundsCleared && ['ALLOW', 'CLARIFY'].includes(turn.safety) && turn.proposals.some(p => p.key === 'need.schedule_kind')) {
    facts.delete('need.starts_at');
    facts.delete('need.ends_at');
  }
  if (turn.priceRetraction && ['CLARIFY', 'REVIEW'].includes(turn.safety)) {
    for (const key of ['need.price_mode', 'need.price_rsd', 'need.price_basis']) facts.delete(key);
  }
  for (const proposal of turn.proposals) facts.set(String(proposal.key), proposal.value);
  return facts;
}

function guardConversationTurn(turn: ParsedTurn, input: string, history: any[], activeFacts: any[], time: ServerTimeContext, contextualLocation?: LocationContext, pendingDeadlineQuestion = false, placeState: NeedPlaceState | null = null): ParsedTurn {
  if (turn.safety === 'BLOCK') return turn;
  // A new, explicitly date-only application deadline has a product-defined
  // end-of-day default. Apply it only to a complete quoted date expression
  // that agrees with the proposed local instant, never an ambiguous fragment,
  // task deadline, explicit hour, existing deadline or rejected policy turn.
  const deadline = turn.proposals.find(p => p.key === 'need.response_deadline');
  const deadlineValue = deadline ? decodeTaskApplicationDeadlineFact(deadline.value) : null;
  const priorDeadline = deadline ? decodeTaskApplicationDeadlineFact(activeFacts.find(f =>
    f.fact_key === 'need.response_deadline' && f.status !== 'UNKNOWN')?.fact_value) : null;
  if (turn.safety === 'ALLOW' && deadline && deadlineValue?.kind === 'AT' && priorDeadline?.kind !== 'AT') {
    const dateOnlyText = (value: string) => value.normalize('NFKC').toLocaleLowerCase('sr')
      .trim().replace(/[.!?]+$/u, '').replace(/\s+/gu, ' ');
    const evidence = String(deadline.evidence ?? '').trim();
    const text = dateOnlyText(input);
    const quote = dateOnlyText(evidence);
    const explicitApplications = /^(?:prijave|пријаве)\s+/u.test(text);
    const dateOnly = (explicitApplications || pendingDeadlineQuestion)
      && text.replace(/^(?:prijave|пријаве)\s+/u, '') === quote
      && /(?:meseca|месеца)$/iu.test(quote);
    const date = dateOnly ? nextMonthDateEvidence(evidence, time.localDate)?.date : null;
    const proposed = serbiaTimeParts(new Date(deadlineValue.at));
    const offset = deadlineValue.at.endsWith('Z') ? '+00:00' : deadlineValue.at.slice(-6);
    if (date && proposed.localDate === date && `${date}T${proposed.localTime}` === deadlineValue.at.slice(0,19)
      && proposed.utcOffset === offset && input.toLocaleLowerCase('sr').includes(evidence.toLocaleLowerCase('sr'))) {
      const nextDate = new Date(Date.parse(`${date}T12:00:00Z`) + 86400000).toISOString().slice(0,10);
      const nextMidnight = serbiaMidnight(nextDate);
      if (nextMidnight) {
        const end = serbiaTimeParts(new Date(Date.parse(nextMidnight) - 1000));
        const at = `${end.localDate}T${end.localTime}${end.utcOffset}`;
        if (end.localDate === date && at !== deadlineValue.at && Date.parse(at) > Date.parse(time.nowUtc)) {
          turn = { ...turn, proposals: turn.proposals.map(p => p === deadline
            ? { ...p, value: { kind: 'AT', at }, displayValue: `Do ${date.split('-').reverse().join('.')} do kraja dana` } : p),
            assistantMessage: `Prijave do ${date.split('-').reverse().join('.')} do kraja dana.`,
            dialogue: turn.dialogue?.questionKey === 'need.response_deadline'
              ? { ...turn.dialogue, next: 'ACK', questionKey: '' } : turn.dialogue };
        }
      }
    }
  }

  // The monetary contract stores whole RSD only. A model that returns the
  // numeral from "100 EUR" as need.price_rsd would silently change its meaning.
  // A bare amount is ambiguous, and a short currency-only correction can refer
  // to the immediately preceding bare-number user turn. Neither is RSD consent.
  const hasAmountIn = (text: string, unit: string) => new RegExp(
    `(?:^|[^\\p{L}\\p{N}])(?:\\d[\\d\\s.,]*\\s*(?:(?:u|na|у|на)\\s+)?${unit}|${unit}\\s*\\d[\\d\\s.,]*)(?=$|[^\\p{L}])`, 'iu').test(text);
  const foreignUnit = '(?:€|eur|evr(?:o|a|i|ima)?|euro|eura|евр(?:о|а|и|има)?|еур(?:о|а)?|[$£¥₽₺₴]|usd|gbp|chf|bam|cad|aud|jpy|cny|huf|rub|try|mkd|all|bgn)';
  const dinarUnit = '(?:rsd|рсд|din(?:ar(?:a|i|e|ima)?)?|дин(?:ар(?:а|и|е|има)?)?)';
  // Owner, 23.11.2026: Gemini understands the person and sends a packet (value + a quote of this message as evidence);
  // the server checks the packet's structure and where each value came from, never which words the person used.
  // Numeric clauses only: the currency attached to a number is structure, not wording.
  const monetaryClauses = (value: string) => value.split(/[;!?\n]|(?<!\d)[.,]|[.,](?!\d)/u).filter(clause => /\d/u.test(clause));
  const priceClauses = monetaryClauses(input);
  const previousUser = [...history].reverse().find(row => row?.role === 'USER');
  const previousAssistant = [...history].reverse().find(row => row?.role === 'ASSISTANT');
  const previousBareAmount = typeof previousUser?.body === 'string' && /\d/u.test(previousUser.body);
  const activeRsdPrice = activeFacts.some(fact => fact.fact_key === 'need.price_rsd' && fact.status !== 'UNKNOWN');
  const foreignOnlyReply = new RegExp(
    `^\\s*(?:(?:ipak|zapravo|mislio sam|mislim|to je|iznos je|cena je|u|na|ипак|заправо|мислио сам|мислим|то је|износ је|цена је|у|на)\\s+)*(?:${foreignUnit})[\\s.!?]*$`, 'iu').test(input);
  const priceProposal = turn.proposals.find(proposal => proposal.key === 'need.price_rsd');
  const foreignFollowup = foreignOnlyReply && (previousBareAmount || activeRsdPrice || !!priceProposal);
  const priceEvidence = typeof priceProposal?.evidence === 'string' ? priceProposal.evidence : '';
  // Currency must be attached to the proposed amount, not merely appear
  // elsewhere in the message (e.g. material 100 RSD; labour budget 500).
  const proposedAmount = Number(priceProposal?.value);
  const proposedAmountToken = Number.isSafeInteger(proposedAmount) && proposedAmount > 0
    ? String(proposedAmount).split('').join('[\\s.,]*') : null;
  // A short answer changes the amount only when its price target is known.
  // Never let a model's redundant full snapshot turn "1500" into a new unit,
  // headcount or schedule. Whole-message matching excludes negations, quotes,
  // additional commands, explicit unit changes and unsupported currencies.
  const amountOnlyInput = input.normalize('NFKC').trim().match(/^(?:(?:(?:promeni(?:te)?|pove[ćc]aj(?:te)?|smanji(?:te)?|stavi(?:te)?|промени(?:те)?|повећај(?:те)?|смањи(?:те)?|стави(?:те)?)\s+(?:(?<commandPriceTarget>cenu|iznos|bud[žz]et|satnicu|цену|износ|буџет|сатницу)\s+)?(?:na|на)\s+)|(?:(?<statedPriceTarget>cena|iznos|bud[žz]et|satnica|цена|износ|буџет|сатница)\s+(?:(?:je|је)\s+)?))?(?<amount>[1-9]\d{0,2}(?:[.,\s]\d{3})+|[1-9]\d*)(?:\s*(?:RSD|рсд|din(?:ara)?|дин(?:ара)?))?[.!\s]*$/iu);
  const amountOnlyValue = amountOnlyInput?.groups?.amount ? Number(amountOnlyInput.groups.amount.replace(/[.,\s]/gu, '')) : null;
  const knownPrice = (key: string) => activeFacts.find(fact => fact.fact_key === key && fact.status !== 'UNKNOWN')?.fact_value;
  const knownBasis = knownPrice('need.price_basis');
  const amountOnlyPriceContext = amountOnlyInput !== null && turn.dialogue?.taskRelation === 'CONTINUE' && !!priceProposal;
  const amountOnlyMismatch = amountOnlyPriceContext && !!priceProposal && proposedAmount !== amountOnlyValue;
  const amountOnlyCorrection = amountOnlyPriceContext && !!priceProposal && !amountOnlyMismatch
    && knownPrice('need.price_mode') === 'MY_PRICE' && activeRsdPrice
    && ['TOTAL', 'PER_PERSON', 'HOURLY'].includes(String(knownBasis));
  if (amountOnlyCorrection) {
    const unit = knownBasis === 'HOURLY' ? '/sat po osobi' : knownBasis === 'PER_PERSON' ? ' po osobi' : ' ukupno';
    turn = { ...turn,
      proposals: [{ ...priceProposal, evidence: input, displayValue: `${proposedAmount} RSD${unit}` }],
      dialogue: { ...turn.dialogue!, next: 'ACK', questionKey: '',
        priceUnit: knownBasis === 'HOURLY' ? 'PER_HOUR' : knownBasis === 'TOTAL' ? 'WHOLE_JOB' : 'UNSPECIFIED',
        schedulePattern: 'UNSPECIFIED' },
      assistantMessage: turn.safety === 'REVIEW' ? 'Ovaj predlog cene treba dodatno proveriti.'
        : `Iznos u nacrtu je ${proposedAmount} RSD${unit}. Ostali uslovi ostaju isti.` };
  } else if (amountOnlyMismatch) {
    // The literal amount also bounds the provider. A mismatched value cannot
    // carry a new price or unrelated fields out of this amount-only request.
    turn = { ...turn, proposals: turn.proposals.filter(proposal => proposal.key === 'need.price_rsd'),
      dialogue: turn.dialogue ? { ...turn.dialogue, priceUnit: 'UNSPECIFIED', schedulePattern: 'UNSPECIFIED' } : undefined };
  }
  // The latest task-price clause wins. A later EUR correction must invalidate
  // an earlier RSD amount even when the same numeral appears in both clauses.
  const numberIn = (text: string) => !!proposedAmountToken
    && new RegExp(`(?:^|[^\\p{N}])${proposedAmountToken}(?=$|[^\\p{N}])`, 'u').test(text);
  const priceClause = priceClauses.filter(clause => numberIn(clause)).at(-1) ?? priceClauses.at(-1) ?? '';
  const amountHasUnit = (text: string, unit: string) => !!proposedAmountToken && new RegExp(
    `(?:^|[^\\p{L}\\p{N}])(?:${unit}\\s*${proposedAmountToken}|${proposedAmountToken}\\s*(?:(?:u|na|у|на)\\s+)?${unit})(?=$|[^\\p{L}\\p{N}])`, 'iu').test(text);
  const proposedRsdExplicit = !!priceProposal && amountHasUnit(priceClause, dinarUnit);
  const proposedForeignExplicit = !!priceProposal && amountHasUnit(priceClause, foreignUnit);
  const foreignPriceProposed = !!priceProposal && (proposedForeignExplicit || hasAmountIn(priceClause, foreignUnit)
    || hasAmountIn(priceEvidence, foreignUnit) && !proposedRsdExplicit || foreignFollowup);
  // The amount stands in this message as a number of its own (not part of a date "7.12" or a time "18:00").
  const amountStandsInInput = !!proposedAmountToken && new RegExp(
    `(?:^|[^\\p{L}\\p{N}.:])${proposedAmountToken}(?![\\p{N}]|[.:]\\d)`, 'u').test(input);
  // "Važi" / "može" confirms an amount only when our previous question stated it
  // (e.g. the computed total for several days). An amount from nowhere is not
  // the person's price, whatever the model proposed.
  const knownRsdAmount = Number(activeFacts.find(fact => fact.fact_key === 'need.price_rsd' && fact.status !== 'UNKNOWN')?.fact_value);
  const amountInPreviousQuestion = typeof previousAssistant?.body === 'string' && previousAssistant.body.trim().endsWith('?')
    && amountHasUnit(previousAssistant.body, dinarUnit) && !amountHasUnit(previousAssistant.body, foreignUnit);
  const previousAmountClause = history.filter(row => row?.role === 'USER').slice(-3)
    .flatMap(row => typeof row.body === 'string' ? monetaryClauses(row.body) : [])
    .filter(clause => numberIn(clause)).at(-1) ?? '';
  const amountInPreviousAnswer = !!previousAmountClause && !amountHasUnit(previousAmountClause, foreignUnit);
  // A foreign numeral from history is not RSD consent. An explicit current RSD
  // amount or a subsequent RSD confirmation question can establish a new amount.
  const historicalForeignAmount = !!priceProposal && !proposedRsdExplicit && !amountInPreviousQuestion
    && amountHasUnit(previousAmountClause, foreignUnit);
  // Provenance: the person said this amount now or a few turns ago, or confirms the amount our own question stated.
  // Keep the existing ambiguous-small-number guard, but an explicit price-only
  // correction of an established RSD price is not ambiguous headcount evidence.
  // Reuse the already matched price target; no second language classifier.
  const explicitAmountCorrection = amountOnlyCorrection && !!(amountOnlyInput?.groups?.commandPriceTarget || amountOnlyInput?.groups?.statedPriceTarget);
  const amountSourced = amountStandsInInput && (proposedAmount >= 100 || proposedRsdExplicit || explicitAmountCorrection) || proposedRsdExplicit || proposedForeignExplicit
    || amountInPreviousQuestion || amountInPreviousAnswer || proposedAmount === knownRsdAmount;
  const spuriousNumericPriceProposal = amountOnlyMismatch || !!priceProposal && !amountSourced;
  // A bad amount proposal must not erase a separate, explicit choice to
  // collect offers. Require the user's words and the mode fact's evidence.
  const quoted = (proposal: { evidence?: unknown }) => typeof proposal.evidence === 'string' && proposal.evidence.trim().length >= 2
    && input.toLocaleLowerCase('sr').includes(proposal.evidence.trim().toLocaleLowerCase('sr'));
  const explicitOffers = turn.proposals.some(proposal => proposal.key === 'need.price_mode' && proposal.value === 'OFFERS' && quoted(proposal));
  // Only a user-stated, task-price EUR amount may invalidate earlier RSD
  // consent. Never let Gemini's display text or fabricated evidence invent
  // currency. Independent task details are retained.
  // Euro counts when it is attached to the proposed amount (or, without a proposal, to a number in this message);
  // "materijal 50 evra; rad 2.000 RSD" keeps the RSD task price.
  const foreignFromUser = foreignFollowup || (priceProposal ? proposedForeignExplicit
    : priceClauses.some(clause => hasAmountIn(clause, foreignUnit)));
  const isForeignStated = foreignFromUser || foreignPriceProposed || historicalForeignAmount;
  if (priceProposal && !isForeignStated
    && (!priceProposal.displayValue || priceProposal.displayValue === `${proposedAmount}`))
    priceProposal.displayValue = `${proposedAmount} RSD`;
  const unsupportedPrice = explicitOffers && !!priceProposal || isForeignStated && !explicitOffers;
  const priceRetraction = foreignFromUser && activeRsdPrice && !explicitOffers
    ? 'UNSUPPORTED_CURRENCY' as const : undefined;
  const priceMessage = isForeignStated
    ? 'Budžet se evidentira u dinarima (RSD). Koji iznos u RSD želite da ponudite ili želite da primate ponude?'
    : '';
  const offerMessage = explicitOffers && !!priceProposal
    ? 'Razumem, tražite ponude.'
    : '';
  const suspectAmountToken = proposedAmountToken ?? priceClauses.join(' ').match(/\d[\d.,]*/u)?.[0]
    ?.replace(/[^\d]/gu, '').split('').join('[\\s.,]*');
  const containsSuspectAmount = (text: string) => !!suspectAmountToken && new RegExp(
    `(?:^|[^\\p{L}\\p{N}])${suspectAmountToken}(?=$|[^\\p{L}\\p{N}])`, 'iu').test(text);
  const withoutUnsupportedPrice = (proposals: ParsedTurn['proposals']) => proposals.filter(proposal => {
    if (proposal.key === 'need.price_mode') return explicitOffers && proposal.value === 'OFFERS';
    if (['need.price_rsd', 'need.price_basis'].includes(proposal.key)) return false;
    // A clean title and job description are independent answers and need not
    // be lost just because the same turn also contained an unsupported price.
    if (['need.title', 'need.description'].includes(proposal.key) && typeof proposal.value === 'string')
      return !hasAmountIn(proposal.value, foreignUnit) && !hasAmountIn(proposal.value, dinarUnit)
        && !(unsupportedPrice && containsSuspectAmount(proposal.value));
    return true;
  });
  // D06: HOURLY always stores the rate for one person for one hour. Neither
  // provider metadata nor an explicit team amount can silently change that
  // basis. Keep the amount itself; headcount and time never multiply this fact.
  const effectivePriceFact = (key: string) => turn.proposals.find(p => p.key === key)?.value
    ?? activeFacts.find(f => f.fact_key === key && f.status !== 'UNKNOWN')?.fact_value;
  const hourly = ['PER_HOUR', 'PER_TEAM_HOUR'].includes(turn.dialogue?.priceUnit ?? '')
    || turn.proposals.some(p => p.key === 'need.price_basis' && p.value === 'HOURLY');
  const teamHourly = turn.dialogue?.priceUnit === 'PER_TEAM_HOUR';
  // A price for the whole team per hour is not stored (D06: one person, one hour); a new team price retracts the old one.
  const hourlyRetraction = teamHourly && !!priceProposal && activeRsdPrice && !explicitOffers && !unsupportedPrice
    && turn.dialogue?.taskRelation === 'CONTINUE' ? 'UNSUPPORTED_PRICE_BASIS' as const : undefined;
  const hourlyMismatch = hourly && !!priceProposal && (teamHourly || effectivePriceFact('need.price_mode') !== 'MY_PRICE'
    || effectivePriceFact('need.price_basis') !== 'HOURLY'
    || !Number.isSafeInteger(effectivePriceFact('need.price_rsd'))
    || Number(effectivePriceFact('need.price_rsd')) < 1
    || ['WHOLE_JOB', 'PER_DAY'].includes(turn.dialogue?.priceUnit ?? ''));
  // A label carried over from earlier turns is not this message's claim: it counts only together with the facts
  // Gemini proposes in this turn (a price for a daily rate, a time for a repeated schedule), so it never loops.
  const perDaySaid = !!priceProposal;
  const repetitionSaid = turn.proposals.some(p => ['need.schedule_kind', 'need.starts_at', 'need.ends_at'].includes(p.key));
  const unitPrice = !explicitOffers && (turn.dialogue?.priceUnit === 'PER_DAY' && perDaySaid
    || hourlyMismatch && !spuriousNumericPriceProposal);
  const repeated = turn.dialogue?.schedulePattern === 'REPEATED' && repetitionSaid;
  const unitAmount = Number(turn.proposals.find(p => p.key === 'need.price_rsd')?.value);
  const unitPriceAmountIn = (text: string) => Number.isSafeInteger(unitAmount) && unitAmount > 0
    && new RegExp(`(?:^|[^\\p{N}])${String(unitAmount).split('').join('[\\s.,]*')}(?=$|[^\\p{N}])`, 'u').test(text);
  const withheldUnitFacts = new Set(['need.price_mode', 'need.price_rsd', 'need.price_basis',
    // A clean title/description is an independent answer; only copy that
    // carries the unsupported amount or schedule stays out of the draft.
    ...turn.proposals.filter(p => ['need.title', 'need.description'].includes(p.key) && (typeof p.value !== 'string'
      || hasAmountIn(p.value, dinarUnit) || hasAmountIn(p.value, foreignUnit) || /\d/u.test(p.value) && (unitPriceAmountIn(p.value) || repeated)))
      .map(p => p.key),
    ...(repeated ? ['need.schedule_kind', 'need.starts_at', 'need.ends_at'] : [])]);
  // For a daily rate Gemini computes the total for the whole period and asks the
  // person to confirm it; the price is written only after that confirmation.
  const priceWriteClaim = (message: string) => /zabele|upisa|sačuva|sacuva|забележ|уписа|сачува/iu.test(message);
  const dailyRateReply = !repeated && !hourlyMismatch && turn.dialogue?.priceUnit === 'PER_DAY' && perDaySaid
    && typeof turn.assistantMessage === 'string' && turn.assistantMessage.trim().endsWith('?')
    && hasAmountIn(turn.assistantMessage, dinarUnit)
    ? (priceWriteClaim(turn.assistantMessage) ? clarificationQuestion(turn.assistantMessage) : turn.assistantMessage)
    : null;
  // A real calculation and confirmation may stay verbatim. If a preceding
  // statement falsely says the day rate was saved, preserve only the useful
  // RSD question, not an unrelated dated question or the false claim.
  const dailyRateQuestion = dailyRateReply && !priceWriteClaim(dailyRateReply)
    && hasAmountIn(dailyRateReply, dinarUnit) ? dailyRateReply : null;
  const unitMessage = repeated
    ? 'USKOČI pravi jedan konkretan zadatak, pa upisujemo prvi termin, a dalje se možete dogovoriti direktno sa izvršiocem 🙂 Kada bi bio taj prvi termin?'
    : hourlyMismatch
      ? `${hourlyRetraction ? 'Prethodna cena više ne važi. ' : ''}Koliko plaćate po satu, za jednu osobu?`
      : 'Cenu po danu ne upisujemo posebno, nego ukupno za ceo zadatak. Koliko dana traje posao, ili koliko dinara nudite ukupno?';
  if (turn.safety === 'REVIEW') {
    // Keep a policy-review decision intact while preventing a mismatched price
    // from reaching its writer. This branch intentionally does not downgrade it.
    let filtered = unsupportedPrice || spuriousNumericPriceProposal ? { ...turn, priceRetraction, proposals: withoutUnsupportedPrice(turn.proposals),
      assistantMessage: spuriousNumericPriceProposal
        ? 'Ovaj zahtev treba dodatno proveriti. Predlog cene nije potkrepljen Vašom porukom.'
        : explicitOffers ? `Ovaj zahtev treba dodatno proveriti. ${offerMessage}`
          : `Ovaj zahtev treba dodatno proveriti. ${priceMessage}` } : turn;
    if (unitPrice || repeated) filtered = { ...filtered,
      priceRetraction: filtered.priceRetraction ?? hourlyRetraction,
      proposals: filtered.proposals.filter(p => !withheldUnitFacts.has(p.key)),
      assistantMessage: unsupportedPrice ? filtered.assistantMessage : `Ovaj zahtev treba dodatno proveriti. ${unitMessage}` };
    return guardTimestampProposals(filtered, input, activeFacts, time, pendingDeadlineQuestion, placeState);
  }
  if (taskFinishOnly(input) && (!contextualLocation || turn.locationAction !== 'CONFIRM_DISPLAYED')
    || contextualLocation && explicitPublicationOnly(input)) {
    // Ending the interview supplies no new terms. Only missing presentation of an existing
    // description may be completed, with literal evidence from that description. Map replies
    // and task/price/schedule ambiguity never take this exception. Semantic accuracy still
    // belongs to the provider; the final review remains an explicit human decision.
    const known = new Map(activeFacts.filter(f => f.status !== 'UNKNOWN').map(f => [f.fact_key, f.fact_value]));
    const description = known.get('need.description');
    const plainFinish = !contextualLocation && turn.dialogue?.taskRelation === 'CONTINUE'
      && turn.dialogue.priceUnit === 'UNSPECIFIED' && turn.dialogue.schedulePattern === 'UNSPECIFIED';
    const proposals = plainFinish && typeof description === 'string' && description.trim()
      ? turn.proposals.filter(proposal => ['need.title', 'need.category'].includes(proposal.key) && !known.has(proposal.key)
        && typeof proposal.evidence === 'string' && proposal.evidence.trim().length >= 3
        && description.includes(proposal.evidence.trim())) : [];
    // Finish cannot bypass the completeness/map checks below.
    turn = { ...turn, proposals, dialogue: turn.dialogue ? { ...turn.dialogue, next: 'REVIEW', questionKey: '' } : undefined,
      assistantMessage: 'Hvala, skoro smo gotovi. Pregled zadatka pojaviće se čim sve proverim.' };
  }
  const clarification = (assistantMessage: string): ParsedTurn => ({ safety: 'CLARIFY', proposals: [], assistantMessage });
  // A contradictory date does not erase independent budget/people/place answers.
  // Synthesized title/description may repeat that invalid date, so withhold them too.
  const clarifySchedule = (assistantMessage: string): ParsedTurn => ({
    ...turn, safety: 'CLARIFY',
    proposals: turn.proposals.filter(p => !['need.schedule_kind', 'need.starts_at', 'need.ends_at',
      'need.title', 'need.description'].includes(p.key)),
    dialogue: turn.dialogue ? { ...turn.dialogue, next: 'CLARIFY', questionKey: '' } : undefined,
    assistantMessage,
  });
  let dialogue = turn.dialogue;
  if (dialogue?.taskRelation === 'DIFFERENT_TASK') return clarification('Za drugi zadatak izaberite „Novi zadatak“ u opcijama razgovora. Ovaj razgovor čuva prethodni zadatak.');
  if (dialogue?.taskRelation === 'UNCLEAR') return clarification('Da li menjate ovaj zadatak ili želite da napravite novi?');
  if (unsupportedPrice) {
    // Keep independently understood job/people/place/time; do not persist a
    // public copy that carries the unsupported amount. A genuinely chosen
    // OFFERS mode is independent of that amount and needs no RSD question.
    // A Gemini question may be useful even when its preceding sentence falsely
    // claimed the EUR price was saved. Keep only the safe question, never the
    // unconfirmed claim or a generic replacement when it already asks for RSD.
    const question = clarificationQuestion(turn.assistantMessage);
    const priceQuestion = question && /(?:iznos|cen|budžet|budzet|цен|износ|буџет|ponud|понуд)/iu.test(question)
      && /(?:RSD|dinar|динар|ponud|понуд)/iu.test(question) ? question : null;
    turn = explicitOffers
      ? { ...turn, proposals: withoutUnsupportedPrice(turn.proposals),
          assistantMessage: offerMessage }
      : { ...turn, safety: 'CLARIFY', priceRetraction, proposals: withoutUnsupportedPrice(turn.proposals),
          dialogue: dialogue ? { ...dialogue, next: 'CLARIFY', questionKey: '' } : undefined,
          assistantMessage: priceQuestion ?? priceMessage };
    dialogue = turn.dialogue;
  } else if (spuriousNumericPriceProposal) {
    // An amount with no source in the conversation is not written; a reply that claims it was saved is replaced.
    const falsePriceClaim = hasAmountIn(turn.assistantMessage, dinarUnit)
      || hasAmountIn(turn.assistantMessage, foreignUnit)
      || /cen(?:a|u|e)\s+(?:je\s+)?\d|цен[ауе]\s+(?:је\s+)?\d/iu.test(turn.assistantMessage);
    turn = { ...turn, safety: 'CLARIFY',
      proposals: withoutUnsupportedPrice(turn.proposals),
      // A computed amount that Gemini asks the person to confirm stays its question (the price is written only after
      // a yes, see amountInPreviousQuestion); only a claim that a price was saved is replaced.
      assistantMessage: falsePriceClaim && !(turn.assistantMessage.trim().endsWith('?') && !!proposedAmountToken
        && !priceWriteClaim(turn.assistantMessage)
        && new RegExp(`(?:^|[^\\p{N}])${proposedAmountToken}(?=$|[^\\p{N}])`, 'u').test(turn.assistantMessage))
        ? 'Da li je taj iznos cena koju nudite? Recite, molim Vas, i da li je ukupno ili po satu.'
        : turn.assistantMessage };
    dialogue = turn.dialogue;
  }
  if (unitPrice || repeated) {
    // An unsupported term does not erase independent answers in the same message.
    // Withhold its dependent facts and synthesized copy: a daily rate or several
    // shifts must not leak into a total price, one appointment or a public summary.
    // In particular, the price for several shifts is not the price for a new single shift.
    const partial = { ...turn, safety: 'CLARIFY' as const,
      priceRetraction: turn.priceRetraction ?? hourlyRetraction,
      proposals: turn.proposals.filter(p => !withheldUnitFacts.has(p.key)),
      dialogue: { ...dialogue!, next: 'CLARIFY', questionKey: '' },
      assistantMessage: unsupportedPrice && !repeated ? turn.assistantMessage : dailyRateQuestion ?? unitMessage };
    // Continue all existing validation, including relative dates and bounded
    // flexible ranges. A pricing clarification must never bypass time guards.
    turn = partial;
    dialogue = partial.dialogue;
  }
  // Deliberately narrow deterministic check. A negation, alternative, quotation
  // or several relative dates must be interpreted in context, never rewritten
  // by a naive keyword replacement. This does not prove arbitrary language true.
  const normalized = input.toLowerCase().replace(/данас/g, 'danas').replace(/прекосутра/g, 'prekosutra').replace(/сутра/g, 'sutra');
  const correctedRelative = normalized.match(/^\s*(?:ne|не)\s+(?:danas|sutra|prekosutra)\s*[,;]?\s*(?:ipak|nego|već|vec|ипак|него|већ)\s+(danas|sutra|prekosutra)[.!?\s]*$/);
  const relative = correctedRelative ?? normalized.match(/^\s*(?:(?:treba mi|termin je|za|треба ми|термин је|за)\s+)?(danas|sutra|prekosutra)[.!?\s]*$/);
  if (relative) {
    const offset = { danas: 0, sutra: 1, prekosutra: 2 }[relative[1]]!;
    const expectedDate = new Date(Date.parse(time.localDate + 'T12:00:00Z') + offset * 86400000).toISOString().slice(0, 10);
    const expectedKind = offset === 0 ? 'TODAY_FLEXIBLE' : offset === 1 ? 'TOMORROW_FLEXIBLE' : null;
    const kind = turn.proposals.find(p => p.key === 'need.schedule_kind')?.value;
    const start = turn.proposals.find(p => p.key === 'need.starts_at')?.value;
    const wrongKind = typeof kind === 'string' && !relativeDateKindMatches(kind, expectedKind, expectedDate, turn.proposals);
    const wrongStart = typeof start === 'string' && Number.isFinite(Date.parse(start))
      && serbiaTimeParts(new Date(start)).localDate !== expectedDate;
    if (wrongKind || wrongStart) return clarifySchedule(
      `Da razjasnimo termin: mislite li na ${expectedDate.split('-').reverse().join('.')}?`);
  }
  // Validate an explicit source/value contradiction even inside a full sentence.
  // This is evidence consistency, not interpretation of negation or alternatives:
  // on conflict ask for a date; never silently substitute one mentioned word.
  for (const proposal of turn.proposals) {
    if (!['need.schedule_kind', 'need.starts_at'].includes(proposal.key)) continue;
    const evidence = String(proposal.evidence ?? '').toLowerCase().trim()
      .replace(/данас/g, 'danas').replace(/прекосутра/g, 'prekosutra').replace(/сутра/g, 'sutra')
      .replace(/[.!?]+$/g, '').trim();
    if (!['danas', 'sutra', 'prekosutra'].includes(evidence)
      || !new RegExp('(?:^|[^\\p{L}])' + evidence + '(?=$|[^\\p{L}])', 'u').test(normalized)) continue;
    const offset = { danas: 0, sutra: 1, prekosutra: 2 }[evidence]!;
    const date = new Date(Date.parse(time.localDate + 'T12:00:00Z') + offset * 86400000).toISOString().slice(0, 10);
    const kind = offset === 0 ? 'TODAY_FLEXIBLE' : offset === 1 ? 'TOMORROW_FLEXIBLE' : null;
    const conflict = proposal.key === 'need.schedule_kind'
      ? !relativeDateKindMatches(proposal.value, kind, date, turn.proposals)
      : typeof proposal.value === 'string' && Number.isFinite(Date.parse(proposal.value))
        && serbiaTimeParts(new Date(proposal.value)).localDate !== date;
    if (conflict) return clarifySchedule('Koji je tačan datum početka zadatka?');
  }
  // A model label alone does not reopen a schedule that is already complete: "Prijave do petka" answers the deadline.
  if (dialogue?.schedulePattern === 'FLEXIBLE_RANGE'
    && (turn.proposals.some(proposal => ['need.schedule_kind', 'need.starts_at', 'need.ends_at'].includes(proposal.key))
      || !activeFacts.some(fact => fact.fact_key === 'need.schedule_kind' && fact.status !== 'UNKNOWN'))) {
    // Provider-owned interpretation of a bounded *choice* of dates must not
    // contradict its typed proposal by turning into unlimited availability.
    // This checks effective facts, so an answer about price/place can retain an
    // already complete range. It neither parses arbitrary user language nor
    // invents dates, removes old facts or authorizes publication.
    const projected = settleAdmittedSchedule(turn, activeFacts, time, placeState);
    const effective = effectiveNeedFacts(activeFacts, projected);
    const start = calendarInstant(effective.get('need.starts_at')), end = calendarInstant(effective.get('need.ends_at'));
    // "Od danas do nedelje" is this week (WEEK_FLEXIBLE): a bounded range just like FLEXIBLE.
    // Owner, 06.12.2026 (AI-7 DEV probe): a deadline alone ("do petka") or an earliest start alone is a complete flexible schedule,
    // never a reason to ask for the other end; a fixed window with a valid start and end ("u subotu od 10 do 14h") is complete
    // whatever the label. Asked only: reversed bounds, or a range label with no usable schedule at all.
    const effectiveKind = String(effective.get('need.schedule_kind'));
    const kindKnown = effective.has('need.schedule_kind');
    const flexibleKind = ['FLEXIBLE', 'WEEK_FLEXIBLE', 'TODAY_FLEXIBLE', 'TOMORROW_FLEXIBLE'].includes(effectiveKind);
    const singleBound = (start !== null) !== (end !== null);
    const complete = start !== null && end !== null ? end > start && (flexibleKind || !kindKnown)
      : (flexibleKind || !kindKnown) && singleBound;
    const fixedComplete = effectiveKind === 'FIXED_WINDOW' && start !== null && (end === null || end > start);
    const bound = turn.proposals.find(p => p.key === (end !== null ? 'need.ends_at' : 'need.starts_at'));
    if ((complete || fixedComplete) && !kindKnown && bound) {
      // Bounds said in THIS message without a kind: a deadline or a range of days is a flexible schedule (the same reading as above).
      turn = { ...turn, proposals: [...turn.proposals, { key: 'need.schedule_kind', value: 'FLEXIBLE',
        displayValue: singleBound ? (end !== null ? 'Do roka' : 'Od navedenog dana') : 'U navedenom periodu',
        evidence: String(bound?.evidence ?? input).slice(0, 500), confidence: 0.9 }] };
    }
    if (!complete && !fixedComplete) {
      // Preserve a partial boundary only after every existing time guard has
      // accepted it. A deadline error may return before checking task bounds;
      // retain the clarification but withhold all unconfirmed schedule proposals.
      const checked = guardTimestampProposals(turn, input, activeFacts, time, pendingDeadlineQuestion, placeState);
      if (checked !== turn) return { ...checked, proposals: checked.proposals.filter(proposal =>
        !['need.schedule_kind', 'need.starts_at', 'need.ends_at'].includes(proposal.key)) };
      const missingBoundary = (start !== null) !== (end !== null)
        ? start !== null ? 'need.ends_at' : 'need.starts_at' : '';
      // No usable bound at all: the model's own question stays (e.g. "ujutru ili uveče?" for "sutra do 8", which the
      // instruction tells it to ask instead of recording a guessed hour). The generic question is only for a reply that asks nothing.
      const ownQuestion = start === null && end === null && ['ASK', 'CLARIFY'].includes(String(dialogue?.next))
        && /[?？]/u.test(turn.assistantMessage);
      return { ...turn, safety: 'CLARIFY',
        // Keep a validated partial boundary as a pending fact. Withhold the
        // schedule kind until the range is complete; never invent its other end.
        // A contradictory complete pair still withholds both proposed bounds.
        proposals: turn.proposals.filter(proposal => proposal.key !== 'need.schedule_kind'
          && (!['need.starts_at', 'need.ends_at'].includes(proposal.key)
            || !projected.scheduleBoundsCleared && !!missingBoundary && proposal.key !== missingBoundary)),
        dialogue: { ...dialogue, next: missingBoundary ? 'ASK' : 'CLARIFY', questionKey: missingBoundary },
        assistantMessage: ownQuestion ? turn.assistantMessage : missingBoundary === 'need.starts_at'
          ? 'Od kog datuma Vam odgovara da se zadatak uradi?'
          : missingBoundary === 'need.ends_at' ? 'Do kog datuma zadatak treba da bude završen?'
            : 'Do kada Vam je ovo potrebno? Možete reći jedan datum ili period, od kog do kog dana 🙂' };
    }
  }
  const timeChecked = guardTimestampProposals(turn, input, activeFacts, time, pendingDeadlineQuestion, placeState);
  if (timeChecked !== turn) return timeChecked;
  turn = settleAdmittedSchedule(turn, activeFacts, time, placeState);
  const proposals = turn.proposals;
  const facts = effectiveNeedFacts(activeFacts, turn);
  // Owner, 06.12.2026: "sutra do 8 uveče" is a deadline, not a start. The review requires a start for FIXED_WINDOW, so a window
  // without one would be asked "u koliko sati počinje", which the person never meant. Only a schedule decided in THIS message is
  // read this way (an older fact is not re-interpreted), only when no start is known or proposed, and the deadline's own quote
  // stays its evidence. A person who does need a fixed hour still says it, and the review shows "do" + the deadline to correct.
  const deadlineNow = proposals.find(proposal => proposal.key === 'need.ends_at');
  if (facts.get('need.schedule_kind') === 'FIXED_WINDOW' && !facts.has('need.starts_at') && calendarInstant(facts.get('need.ends_at')) !== null
    && (deadlineNow || proposals.some(proposal => proposal.key === 'need.schedule_kind'))) {
    facts.set('need.schedule_kind', 'FLEXIBLE');
    const at = proposals.findIndex(proposal => proposal.key === 'need.schedule_kind');
    if (at >= 0) proposals[at] = { ...proposals[at], value: 'FLEXIBLE', displayValue: 'Do roka' };
    else proposals.push({ key: 'need.schedule_kind', value: 'FLEXIBLE', displayValue: 'Do roka', evidence: String(deadlineNow?.evidence ?? '') });
  }
  // Contextual map questions remain about the visible place. All safety, task,
  // time, price and typed-fact guards above still run; generic ACK/review prose does not replace them.
  if (contextualLocation) {
    const effectiveGeography = proposals.find(p => p.key === 'need.task_geography')?.value
      ?? activeFacts.find(f => f.fact_key === 'need.task_geography' && f.status !== 'UNKNOWN')?.fact_value;
    const effectiveHandoff = proposals.find(p => p.key === 'need.handoff')?.value
      ?? activeFacts.find(f => f.fact_key === 'need.handoff' && f.status !== 'UNKNOWN')?.fact_value;
    if(dialogue?.next==='REVIEW'&&((effectiveGeography as any)?.mode==='REMOTE'||(effectiveGeography as any)?.acceptsRemote===true)&&!decodeServiceHandoff(effectiveHandoff))
      return {...turn,proposals,assistantMessage:'Kako želite da preuzmete rezultat: digitalno, slanjem ili lično?'};
    // A REVIEW plan cannot skip the visible, still unconfirmed map step.
    // Direct explanations and genuine confirmations retain their own response.
    const pendingMapReview = dialogue?.next === 'REVIEW' && turn.locationAction !== 'CONFIRM_DISPLAYED'
      && (effectiveGeography as any)?.mode !== 'REMOTE';
    return { ...turn, proposals, ...(pendingMapReview ? {
      assistantMessage: contextualLocation.phase === 'PROPOSAL' || turn.locationAction === 'CORRECT'
        ? 'Još treba da proverite predloženo mesto na mapi i potvrdite potrebne tačke.'
        : 'Za ovu tačku još nemamo jednoznačno mesto. U kom je gradu i koji naziv ili orijentir da potražimo?'
    } : {}) };
  }
  if (!facts.has('need.people_needed') && dialogue?.next === 'REVIEW') {
    facts.set('need.people_needed', 1);
    proposals.push({ key: 'need.people_needed', value: 1, displayValue: '1 izvršilac', evidence: 'Podrazumevano za pojedinačni zadatak' });
  }
  if (!facts.has('need.task_country_code')) {
    facts.set('need.task_country_code', 'RS');
    if (dialogue?.next === 'REVIEW') {
      proposals.push({ key: 'need.task_country_code', value: 'RS', displayValue: 'Srbija', evidence: 'Podrazumevano za izdanje za Srbiju' });
    }
  }
  // The state after this message: use the same settled schedule and proposal array the writer will receive.
  // BEFORE this message the model saw needProcessState; do not ask again for a fact supplied or retained now.
  const missing = needMissingFacts(facts);
  const geography = facts.get('need.task_geography') as any;
  const place = { geography: geography && typeof geography === 'object' ? geography : null,
    exactAddress: typeof facts.get('need.exact_address') === 'string' ? facts.get('need.exact_address') as string : null };
  let assistantMessage = turn.assistantMessage;
  const placeChanged = proposals.some(p => ['need.task_geography', 'need.task_country_code', 'need.exact_address'].includes(p.key));
  const mapPending = mapStepPending(place, placeState, placeChanged);
  const personAsks = /[?？]\s*$/u.test(input.trim());
  // The one fallback of the ordinary conversation: used only when the model's own reply does not ask for what is still required.
  const stillNeeded = () => {
    const key = missing.find(key => NEED_MISSING_WORDS[key]);
    return key ? `Hvala! Još mi treba ${NEED_MISSING_WORDS[key]}.` : turn.assistantMessage;
  };
  if (dialogue?.next === 'ASK') {
    // A city alone does not answer which part of it while the map cannot open yet: a question about the place stays the model's.
    const placeDetailWanted = dialogue.questionKey === 'need.task_geography' && !!place.geography && place.geography.mode !== 'REMOTE'
      && !mapCanOpen(place, false);
    const clarifyingApplicationDeadline = applicationDeadlineEnabled() && dialogue.questionKey === 'need.response_deadline'
      && !facts.has('need.response_deadline') && pendingDeadlineQuestion;
    // Use the effective facts, including this very reply. A general description does not prove its scope is clear.
    const askingAlreadyKnown = dialogue.questionKey !== 'need.description' && facts.has(dialogue.questionKey);
    const clarifyingScope = turn.safety === 'CLARIFY' && dialogue.questionKey === 'need.description';
    if (!missing.length && geography?.mode === 'REMOTE' && !clarifyingApplicationDeadline && !clarifyingScope && !personAsks) {
      // A complete REMOTE draft does not wait for optional questions; the review is prepared by the app, not by this reply.
      assistantMessage = 'Super, imam sve što mi treba 🙂 Pregled zadatka pojaviće se čim ga server potvrdi, a ništa se ne objavljuje bez Vaše potvrde.';
      dialogue = { ...dialogue, next: 'REVIEW', questionKey: '' };
    } else if (askingAlreadyKnown && !placeDetailWanted && !clarifyingApplicationDeadline && !personAsks) {
      // Asking again for what is already known was the loop of the WI-30 check; the next real step is said instead.
      assistantMessage = missing.length ? stillNeeded() : needNextStepMessage(place, mapPending);
      const key = missing[0];
      dialogue = { ...dialogue, next: key ? 'ASK' : 'ACK', questionKey: key ?? '' };
    } else if (missing.length && !turn.assistantMessage.includes('?') && !clarifyingApplicationDeadline && !personAsks) {
      // ASK without a question: something required is still missing, so it is asked.
      assistantMessage = stillNeeded();
      dialogue = { ...dialogue, questionKey: missing[0] };
    }
  } else if (dialogue?.next === 'REVIEW' && missing.length && !turn.assistantMessage.includes('?')) {
    // "Ready" while something required is missing is not said: the missing piece is asked.
    assistantMessage = stillNeeded();
  } else if (!missing.length && mapPending === true && (!personAsks || dialogue?.next === 'REVIEW')
    && /nacrt|pregled|нацрт|преглед/iu.test(turn.assistantMessage) && !/map|мап/iu.test(turn.assistantMessage)) {
    // AI-7: the server KNOWS a point of the current place still waits on the map, so "the draft is ready" is not said; the real
    // next step is. Without that knowledge (no placeState) the model's reply stays. "Može li sad pregled?" answered with a review
    // invitation gets the honest answer; an answer to another question stays the model's.
    assistantMessage = personAsks ? 'Još ne: prvo označite i potvrdite mesto na mapi, a pregled zadatka se zatim pojavljuje sam.'
      : needNextStepMessage(place, true);
    // This is guidance to the map, not a REVIEW invitation or a classification result.
    if (dialogue?.next === 'REVIEW') dialogue = { ...dialogue, next: 'ACK', questionKey: '' };
  }
  // ACK is not permission to replace the answer with another robotic template.
  // The validated assistantMessage is already bounded and is not publication authority.
  return { ...turn, proposals, assistantMessage, dialogue,
    ...(placeState && !missing.length ? { stepChecked: true, ...(mapPending === true ? { nextStep: needNextStepMessage(place, true) } : {}) } : {}) };
}

Deno.serve(async (req: Request) => {
  const requestStartedAt = Date.now();
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return response(405, { code: 'METHOD_NOT_ALLOWED', message: 'Koristite POST.' });
  const authorization = req.headers.get('Authorization') ?? '';
  if (!/^Bearer [^\s]+$/.test(authorization)) return response(401, { code: 'AUTH_REQUIRED', message: 'Prijavite se da biste nastavili.' });
  let body: any;
  try { body = (await boundedJson(req, {}, 10485760, 15000, req.signal)).data; }
  catch { return response(400, { code: 'INVALID_JSON', message: 'Zahtev nije ispravan.' }); }
  if (!object(body) || Object.keys(body).some(key => !['conversationId', 'text', 'clientRequestId', 'mode', 'locationContext', 'imageBase64', 'imageMime'].includes(key)))
    return response(400, { code: 'REQUEST_INVALID', message: 'Zahtev nije ispravan.' });
  const locationMode = body.mode === 'locationReply';
  const recoveryMode = body.mode === 'CHECK_PREPARED' || body.mode === 'RESUME_PREPARED' ? body.mode : null;
  if (recoveryMode && (!exact(body, ['mode', 'conversationId', 'clientRequestId']) || !isUuid(body.clientRequestId)))
    return response(400, { code: 'REQUEST_INVALID', message: 'Zahtev nije ispravan.' });
  const locationContext: LocationContext | undefined = locationMode && validLocationContext(body.locationContext) ? body.locationContext : undefined;
  if (locationMode && (!locationContext || !exact(body, ['mode', 'conversationId', 'text', 'clientRequestId', 'locationContext']))
    || !locationMode && !recoveryMode && (Object.hasOwn(body, 'mode') || Object.hasOwn(body, 'locationContext')))
    return response(400, { code: 'LOCATION_CONTEXT_INVALID', message: 'Ponovo otvori prikaz mesta.' });
  if (locationMode && req.headers.get('Accept')?.split(',').some(value => value.trim() === 'text/event-stream'))
    return response(406, { code: 'LOCATION_STREAM_UNSUPPORTED', message: 'Odgovor o mestu koristi potvrđen pojedinačni odgovor.' });
  const conversationId = typeof body.conversationId === 'string' ? body.conversationId.trim().toLowerCase() : '';
  const text = typeof body.text === 'string' ? body.text.trim() : '';
  let imageBase64: string | undefined = undefined;
  let imageMime: string | undefined = undefined;
  if (body.imageBase64 !== undefined || body.imageMime !== undefined) {
    if (typeof body.imageBase64 !== 'string' || typeof body.imageMime !== 'string' ||
        !['image/jpeg', 'image/png', 'image/webp'].includes(body.imageMime) ||
        body.imageBase64.length === 0 || body.imageBase64.length > 7000000) {
      return response(400, { code: 'IMAGE_INVALID', message: 'Slika nije ispravna (dozvoljeni formati su JPEG, PNG i WebP do 5MB).' });
    }
    imageBase64 = body.imageBase64;
    imageMime = body.imageMime;
  }
  if (!isUuid(conversationId)) return response(400, { code: 'CONVERSATION_ID_INVALID', message: 'Nacrt Zadatka nije ispravan.' });
  if (!recoveryMode && ((!text && !imageBase64) || text.length > 4000)) return response(400, { code: 'MESSAGE_INVALID', message: 'Unesite poruku do 4.000 znakova ili fotografiju.' });
  let effectiveUserMessage = text || (imageBase64 ? 'Poslao sam fotografiju zadatka.' : '');
  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const anonKey = readSupabasePublishableKey(name => Deno.env.get(name)) ?? '';
  if (!supabaseUrl || !anonKey) return response(500, { code: 'SERVER_CONFIG_ERROR', message: 'Serverska konfiguracija nije dostupna.' });
  let accountId: string;
  try {
    // Actual Auth user verification; neither body IDs nor editable JWT metadata
    // are accepted as the account identity used by the service-only completion.
    const verified = await boundedJson(supabaseUrl + '/auth/v1/user', {
      headers: { apikey: anonKey, Authorization: authorization },
    }, 65536, 5000, req.signal, true);
    if (!verified.ok && (verified.status === 401 || verified.status === 403))
      return response(401, { code: 'AUTH_REQUIRED', message: 'Prijavite se da biste nastavili.' });
    if (!verified.ok || !isUuid(verified.data?.id))
      return response(503, { code: 'AUTH_UNAVAILABLE', message: 'Provera naloga trenutno nije dostupna. Pokušaj ponovo.' });
    accountId = verified.data.id.toLowerCase();
  } catch { return response(503, { code: 'AUTH_UNAVAILABLE', message: 'Provera naloga trenutno nije dostupna. Pokušaj ponovo.' }); }
  // A capability read cannot consume the six inference admissions or make a
  // later explicit resume unavailable merely because the person checked it.
  const release = recoveryMode === 'CHECK_PREPARED' ? () => {} : admitUser(accountId);
  if (!release) return response(429, { code: 'AI_RATE_LIMITED', message: 'Sačekajte trenutak pre sledeće poruke.' });
  const availabilityDiagnostics = req.headers.get(AI_DIAGNOSTICS_HEADER) === AI_DIAGNOSTICS_VERSION;
  const wantsStream = req.headers.get('Accept')?.split(',').some(value => value.trim() === 'text/event-stream') === true;
  // ID-only recovery has no caller-owned text against which a client could
  // validate advisory intent metadata. The canonical conversation remains authoritative.
  const wantsIntent = !recoveryMode && req.headers.get(INTERVIEW_INTENT_HEADER) === INTERVIEW_INTENT_CAPABILITY;
  // Versioned opt-in. Older clients keep the exact accepted→final event shape.
  const wantsProvisional = wantsStream && req.headers.get(AI_PROVISIONAL_STREAM_HEADER) === AI_PROVISIONAL_STREAM_VERSION;
  let completedIntentHint: ReturnType<typeof conversationIntentHint> = null;
  let detachedRelease = false;
  let requestId = '', attemptId: string | null = null, claimedTurnId: string | null = null;
  // Media/location have distinct admission/hash contracts; the bounded text
  // rollout does not silently reinterpret them or widen its SQL payload.
  const preparedPath = preparedAiInputEnabled(name => Deno.env.get(name)) && !locationMode && !imageBase64;
  let preparedRecovery: PreparedInput | null = null, preparedSourceContext: any = null;
  let preparationStarted = false, preparedPermissionGranted = false;
  let retirementStarted = false;
  let serviceRoleKey = '';
  const rpc = (name: string, args: Record<string, unknown>, signal?: AbortSignal, timeout = 8000) => boundedJson(supabaseUrl + '/rest/v1/rpc/' + name, {
    method: 'POST', headers: supabaseServiceHeaders(serviceRoleKey, { 'Content-Type': 'application/json' }),
    body: JSON.stringify(args),
  }, name.includes('_prepared_input_') ? 1048576 : 524288, timeout, signal);
  const identityArgs = () => ({ p_account_id: accountId, p_conversation_id: conversationId, p_client_request_id: requestId });
  const retireAttempt = async () => {
    if (!attemptId || retirementStarted) return;
    // A lost preparation acknowledgement or disconnected phone can still have
    // a recoverable, undispatched snapshot. Preserve its original lease/state.
    if (preparedPath && (preparationStarted || preparedRecovery) && !preparedPermissionGranted) return;
    retirementStarted = true;
    try {
      // Independent bounded metadata settlement. PKG-039 SQL only ends the same
      // PROCESSING attempt; SUCCEEDED/cancelled are preserved, dispatch never reset.
      await rpc('rpc_ai_fail_need_turn_v2_service', { ...identityArgs(), p_attempt_id: attemptId }, undefined, 5000);
    } catch { /* Durable sweep remains the fallback; no inference retry/refund. */ }
  };
  try {
    const conversationQuery = await boundedJson(supabaseUrl + '/rest/v1/ai_conversations?id=eq.' + encodeURIComponent(conversationId) +
      '&purpose=eq.NEED_INTAKE&select=id,account_id,fact_schema_version,status&limit=1', {
      headers: { apikey: anonKey, Authorization: authorization },
    }, 8192, 8000, req.signal);
    if (!conversationQuery.ok) return response(502, { code: 'CONVERSATION_READ_FAILED', message: 'Nacrt nije mogao da se proveri.' });
    const rows = conversationQuery.data;
    if (!Array.isArray(rows) || rows.length !== 1 || !sameUuid(rows[0]?.id, conversationId) || !sameUuid(rows[0]?.account_id, accountId))
      return response(404, { code: 'CONVERSATION_NOT_FOUND', message: 'Nacrt nije dostupan ovom nalogu.' });
    const schemaVersion: FactSchemaVersion = rows[0].fact_schema_version === NEED_FACT_SCHEMA_V2 ? NEED_FACT_SCHEMA_V2 : LEGACY_FACT_SCHEMA_V1;
    if (schemaVersion === NEED_FACT_SCHEMA_V2) {
      const allowedKeys = recoveryMode ? ['mode', 'conversationId', 'clientRequestId'] : locationMode
        ? ['mode', 'conversationId', 'text', 'clientRequestId', 'locationContext']
        : ['conversationId', 'text', 'clientRequestId', ...(imageBase64 ? ['imageBase64', 'imageMime'] : [])];
      if (!exact(body, allowedKeys) || !isUuid(body.clientRequestId))
        return response(400, { code: 'CLIENT_REQUEST_ID_INVALID', message: 'Ponovo otvorite unos pre slanja.' });
      requestId = body.clientRequestId.toLowerCase();
    } else if (!exact(body, ['conversationId', 'text']) || rows[0].status !== 'OPEN') {
      return response(409, { code: 'CONVERSATION_NOT_OPEN', message: 'Ovaj razgovor više nije otvoren.' });
    }
    serviceRoleKey = readSupabaseServiceKey(name => Deno.env.get(name)) ?? '';
    if (!serviceRoleKey) return response(500, { code: 'SERVER_CONFIG_ERROR', message: 'Serverska konfiguracija nije dostupna.' });
    let history: any[], activeFacts: any[], placeState: NeedPlaceState | null = null, priorClassification: NeedPriorClassification | null = null;
    if (recoveryMode) {
      const runtimeReady = preparedPath && schemaVersion === NEED_FACT_SCHEMA_V2
        && Deno.env.get('AI_PROVIDER') === 'gemini' && Deno.env.get('GEMINI_MODEL') === 'gemini-3.8-flash'
        && !!Deno.env.get('GEMINI_API_KEY') && aiProviderRuntimeEnabled(name => Deno.env.get(name));
      if (!runtimeReady) return recoveryMode === 'CHECK_PREPARED'
        ? response(200, preparedRecoveryStatus(identityArgs(), 'UNAVAILABLE'))
        : response(409, { code: 'AI_PREPARED_RECOVERY_UNAVAILABLE' });
      let saved;
      try { saved = await readPreparedInputByIdentity({rpc,identity:identityArgs(),purpose:'NEED_SERVICE',signal:req.signal}); }
      catch { return response(409, { code: 'AI_PREPARED_RECOVERY_NOT_CONFIRMED' }); }
      if (recoveryMode === 'CHECK_PREPARED') return response(200, preparedRecoveryStatus(identityArgs(), saved.state));
      if (saved.state !== 'PREPARED' || !saved.snapshot) return response(409, { code: 'AI_PREPARED_RECOVERY_UNAVAILABLE' });
      // Resume the existing SQL-owned command. No claim, text substitution,
      // new reservation or lease extension is permitted by this route.
      preparedRecovery = saved as PreparedInput;
      effectiveUserMessage = preparedRecovery.snapshot.input.userText;
      attemptId = preparedRecovery.snapshot.attemptId; claimedTurnId = preparedRecovery.snapshot.turnId;
      preparedSourceContext = preparedRecovery.snapshot.sourceContext;
      if (!validClaimContext(preparedSourceContext)) throw new Error('AI_CONTEXT_INVALID');
      history = preparedSourceContext.history; activeFacts = preparedSourceContext.activeFacts;
      priorClassification = claimPriorClassification(preparedSourceContext.classification);
    } else if (schemaVersion === NEED_FACT_SCHEMA_V2) {
      const result = await rpc(locationMode ? 'rpc_ai_claim_need_location_turn_v1_service' : 'rpc_ai_claim_need_turn_v2_service',
        { ...identityArgs(), p_user_message: effectiveUserMessage, ...(locationContext ? { p_location_context: locationContext } : {}) }, req.signal);
      if (!result.ok) {
        const name = result.data?.message;
        if (name === 'LOCATION_VERSION_CONFLICT' || name === 'LOCATION_CONTEXT_INVALID')
          return response(409, { code: name, message: 'Mesto je promenjeno. Pogledaj trenutni predlog pre odgovora.' });
        if (name === 'AI_RATE_LIMITED') return response(429, { code: 'AI_RATE_LIMITED', message: 'Sačekajte trenutak pre sledeće poruke.' });
        if (name === 'AI_REQUEST_ID_REUSED') return response(409, { code: 'AI_REQUEST_ID_REUSED', message: 'Ovaj pokušaj pripada drugoj poruci. Proverite razgovor.' });
        return response(502, { code: 'AI_TURN_NOT_CONFIRMED', message: 'Proverite ishod poruke pre nastavka.' });
      }
      const value = result.data;
      if (!exact(value, ['turn', 'claim']) || !validTurn(value.turn, conversationId, requestId)) throw new Error('AI_CLAIM_INVALID');
      if (value.claim === null) {
        if (preparedPath && value.turn.state === 'PROCESSING') {
          const saved = await readPreparedInput({rpc,identity:identityArgs(),purpose:'NEED_SERVICE',userText:effectiveUserMessage,signal:req.signal});
          if (saved.state === 'PREPARED' && saved.snapshot) {
            if (saved.snapshot.turnId !== value.turn.turnId) throw new Error('AI_CLAIM_INVALID');
            preparedRecovery = saved as PreparedInput;
          }
        }
        if (!locationContext && !preparedRecovery) return turnResponse(value.turn);
        if (locationContext) {
        const read = await rpc('rpc_ai_read_need_location_turn_v1_service', identityArgs(), req.signal);
        if (!read.ok || !validLocationEnvelope(read.data, locationContext, turn => validTurn(turn, conversationId, requestId))) throw new Error('AI_TURN_RECEIPT_INVALID');
        return response(read.data.turn.state === 'SUCCEEDED' ? 200 : read.data.turn.state === 'PROCESSING' ? 202 : 409, read.data);
        }
      }
      const claim = preparedRecovery ? {attemptId:preparedRecovery.snapshot.attemptId,context:preparedRecovery.snapshot.sourceContext} : value.claim;
      if (!preparedRecovery && (value.turn.state !== 'PROCESSING' || !exact(claim, ['attemptId', 'leaseExpiresAt', 'context']) || !isUuid(claim.attemptId) ||
        typeof claim.leaseExpiresAt !== 'string' || !Number.isFinite(Date.parse(claim.leaseExpiresAt)) || Date.parse(claim.leaseExpiresAt) <= Date.now())
        ) throw new Error('AI_CLAIM_INVALID');
      attemptId = claim.attemptId; claimedTurnId = value.turn.turnId;
      if (!validClaimContext(claim.context)) throw new Error('AI_CONTEXT_INVALID');
      preparedSourceContext = claim.context;
      history = claim.context.history; activeFacts = claim.context.activeFacts; placeState = claimPlaceState(claim.context.placeState);
      priorClassification = claimPriorClassification(claim.context.classification);
    } else {
      const headers = { apikey: anonKey, Authorization: authorization };
      const [messages, facts] = await Promise.all([
        boundedJson(supabaseUrl + '/rest/v1/ai_messages?conversation_id=eq.' + encodeURIComponent(conversationId) +
          '&select=role,body,sequence_no&order=sequence_no.desc&limit=40', { headers }, 262144, 8000, req.signal),
        boundedJson(supabaseUrl + '/rest/v1/ai_structured_facts?conversation_id=eq.' + encodeURIComponent(conversationId) +
          '&fact_key=in.(' + encodeURIComponent(AI_CONTEXT_FACT_KEYS.map(key => JSON.stringify(key)).join(',')) +
          ')&superseded_at=is.null&select=fact_key,fact_value,value_type,display_value,fact_schema_version,status,source,created_at&order=created_at.asc', { headers }, 262144, 8000, req.signal),
      ]);
      if (!messages.ok || !facts.ok || !Array.isArray(messages.data) || !Array.isArray(facts.data)) throw new Error('AI_CONTEXT_INVALID');
      history = [...messages.data].reverse(); activeFacts = facts.data;
    }
    const geminiKey = Deno.env.get('GEMINI_API_KEY') ?? '', geminiModel = Deno.env.get('GEMINI_MODEL') ?? '';
    const provider = Deno.env.get('AI_PROVIDER') ?? '';
    const timeContext = preparedRecovery?.snapshot.input.runtime.timeContext ?? serverTimeContext(new Date());
    const execute = async (onText?: (delta: string) => void, clientSignal: AbortSignal = req.signal, onTextComplete?: () => void) => {
    // Before dispatch, a disconnected phone cancels the turn. Once dispatch is
    // durably persisted, the paid provider answer, guards and exact SQL
    // completion finish in the background (bounded by the research deadline,
    // provider timeout and SQL lease/cancellation checks); the client reconciles
    // through the existing readback/recovery path instead of a second call.
    const providerAbort = new AbortController();
    let dispatchCommitted = false;
    const forwardClientAbort = () => { if (!dispatchCommitted) providerAbort.abort(); };
    clientSignal.addEventListener('abort', forwardClientAbort, { once: true });
    if (clientSignal.aborted) providerAbort.abort();
    const commitDispatch = () => {
      if (providerAbort.signal.aborted) return;
      dispatchCommitted = true; clientSignal.removeEventListener('abort', forwardClientAbort);
    };
    const signal = providerAbort.signal;
    let aiTurn: ParsedTurn;
    // One paid response; usage is accounted even if its semantic output is refused.
    let reportedUsage: GeminiUsage | null = null;
    let research: ReturnType<typeof createResearchDeadline> | null = null;
    let pendingClarificationHint: any = preparedRecovery?.snapshot.input.runtime.pendingClarificationHint ?? null;
    const singlePassActive = preparedRecovery?.snapshot.input.runtime.singlePassActive ?? isLiveTaxonomyIntake();
    let fullCatalog: Awaited<ReturnType<typeof loadFullCatalogTree>> | null = null;
    let taxonomyDecisions: any[] = [];
    const taskDraftRevision = history.reduce((latest: number, row: any) =>
      Number.isSafeInteger(row?.sequence_no) ? Math.max(latest, row.sequence_no) : latest, 0);
    try {
      if (wantsStream && (schemaVersion !== NEED_FACT_SCHEMA_V2 || provider !== 'gemini' || geminiModel !== 'gemini-3.8-flash')) {
        await retireAttempt();
        return response(503, { code: 'AI_STREAM_NOT_CONFIGURED', message: 'Razgovor uživo još nije podešen.' });
      }
      // Every new inference uses the approved provider and shared reservation,
      // regardless of Accept or historical optional environment flags. Legacy
      // conversations retain their history/manual writers, but have no durable
      // V2 operation identity with which to authorize a new paid attempt.
      if (schemaVersion !== NEED_FACT_SCHEMA_V2 || provider !== 'gemini' || geminiModel !== 'gemini-3.8-flash'
        || !geminiKey || !aiProviderRuntimeEnabled((key:string)=>Deno.env.get(key))) {
        await retireAttempt();
        return response(503, { code: 'AI_PROVIDER_NOT_CONFIGURED', message: 'AI obrada još nije aktivirana na serveru.' });
      }
      if (!preparedPath) {
      const budget = await reserveAiTestBudget({ supabaseUrl, serviceRoleKey, accountId, operationId: requestId, kind: 'LLM', signal });
      if (!budget.admitted || budget.replay) {
        await retireAttempt();
        return response(503, { code: budget.code, message: 'AI zahtev trenutno nije odobren. Proverite ishod prethodne poruke pre ponovnog slanja.' });
      }
      if (schemaVersion === NEED_FACT_SCHEMA_V2) {
        // Persist dispatch intent before any provider I/O. Lost ACK, timeout or
        // response parsing failure cannot authorize another billable attempt.
        const dispatched = await rpc('rpc_ai_dispatch_need_turn_v2_service', { ...identityArgs(), p_attempt_id: attemptId }, signal);
        if (!dispatched.ok || dispatched.data !== true) {
          await retireAttempt();
          return response(409, { code: 'AI_TURN_NOT_CONFIRMED', message: 'Proverite ishod poruke pre nastavka.' });
        }
        commitDispatch();
      }
      }
      // The same deadline covers catalog loading and the foreground model.
      research = createResearchDeadline(signal, requestStartedAt);
      // Historical rollout flag now selects the full-catalog, one-call path.
      // Keep the same DEV/account admission until a separately verified rollout.
      if (preparedRecovery) {
        const catalog = preparedRecovery.snapshot.input.catalog;
        fullCatalog = restorePreparedCatalog(catalog);
      } else if (singlePassActive) {
        // These reads are independent: start both before awaiting either so
        // catalog latency does not serially delay the clarification hint (or vice versa).
        const [catalog, clarificationHint] = await Promise.all([
          measureAiPhase('NEED_FULL_CATALOG', () => loadFullCatalogTree(
            (name: string, args: Record<string, unknown>, sig?: AbortSignal, t?: number) => rpc(name, args, sig ?? research!.signal, t ?? 2500),
            research.signal, { conditionalSnapshot: Deno.env.get('USKOCI_AI_CATALOG_CONDITIONAL_SNAPSHOT') === 'true' })).catch(() => null),
          fetchUnconsumedClarificationHint(null, conversationId, taskDraftRevision).catch(() => null),
        ]);
        fullCatalog = catalog;
        pendingClarificationHint = clarificationHint;
      }
      // An existing category cannot predict whether this message changes work,
      // scope or execution. Keep the already loaded compact catalog and its
      // decision schema in the SAME request, including natural/Cyrillic edits.
      // Cold recovery still obeys the exact stored request and parser contract.
      const needsTree = preparedRecovery?.snapshot.input.runtime.needsTree ?? singlePassActive;
      // Opt in only after the paired SQL/marketplace rollout. An already frozen
      // request uses its exact schema capability, not today's environment.
      const mixedExecution = singlePassActive && (preparedRecovery
        ? preparedRecovery.snapshot.input.providerRequest?.generationConfig?.responseSchema?.properties?.facts?.items?.properties?.valueJson?.description === MIXED_GEOGRAPHY_SCHEMA_DESCRIPTION
        : Deno.env.get('USKOCI_NEED_MIXED_EXECUTION_ENABLED') === 'true');
      const maxProposals = preparedRecovery?.snapshot.input.runtime.maxProposals
        ?? (!locationContext && req.headers.get(NEED_FACT_TURN_CAPABILITY_HEADER) === NEED_FACT_TURN_CAPABILITY_VERSION ? MAX_AI_NEED_FACT_V2_PROPOSALS : 12);
      const admitPrepared = async (providerRequest: Record<string,unknown>): Promise<PreparedInput> => {
        const options = {rpc,identity:identityArgs(),purpose:'NEED_SERVICE' as const,userText:effectiveUserMessage,signal:research!.signal};
        if (!preparedRecovery) preparationStarted = true;
        const prepared = preparedRecovery ?? await prepareAiInput({...options,attemptId:attemptId!,input:{
          schemaVersion:'R06_TEXT_INPUT_V1',model:geminiModel,userText:effectiveUserMessage,providerRequest,
          catalog:preparedCatalogEnvelope(fullCatalog),
          runtime:{schemaVersion:'R06_NEED_RUNTIME_V1',sourceContext:preparedSourceContext,timeContext,singlePassActive,
            pendingClarificationHint,needsTree,maxProposals},
        }});
        if (prepared.snapshot.turnId !== claimedTurnId || prepared.snapshot.attemptId !== attemptId) throw new Error('AI_CLAIM_INVALID');
        const dispatched = await dispatchPreparedInput({...options,prepared});
        if (!dispatched.dispatched) throw new Error('R06_INPUT_NOT_DISPATCHED');
        preparedPermissionGranted = true;
        commitDispatch();
        return prepared;
      };

      aiTurn = await callGemini(geminiKey, geminiModel, schemaVersion, history, activeFacts, effectiveUserMessage, timeContext, research.signal, onText,
        (usage) => { reportedUsage = usage; }, locationContext, imageBase64, imageMime, pendingClarificationHint,
        maxProposals,
        needsTree ? {catalog:fullCatalog,onDecisions:(decisions) => { taxonomyDecisions=decisions; }} : undefined,
        preparedPath ? {current:preparedRecovery,admit:admitPrepared} : undefined,mixedExecution,onTextComplete,placeState,priorClassification);
      if (locationContext) {
        // A validated answer to the shown question (e.g. 'to je to') stays a map
        // confirmation. Explicit task publication can never take that route.
        if (!aiTurn.intentAllowsChanges || explicitPublicationOnly(effectiveUserMessage) || taskFinishOnly(effectiveUserMessage) && aiTurn.locationAction !== 'CONFIRM_DISPLAYED') aiTurn.locationAction = 'CONTINUE';
        else if (!aiTurn.locationAction || aiTurn.safety !== 'ALLOW') aiTurn.locationAction = 'CLARIFY';
      }
    } catch (providerError: any) {
      console.error('AI_PROVIDER_FAILED', providerFailureClass(providerError));
      await retireAttempt();
      if (availabilityDiagnostics && providerError instanceof GeminiCreditsUnavailableError) return response(503, { code: AI_CREDITS_UNAVAILABLE });
      return response(502, { code: 'AI_PROVIDER_FAILED', message: 'AI obrada trenutno nije uspela. Proverite ishod pre nastavka.' });
    } finally {
      research?.dispose();
      clientSignal.removeEventListener('abort', forwardClientAbort);
      if (reportedUsage) {
        const usageSnapshot = reportedUsage;
        const recordUsage = async () => {
          try {
            await rpc('rpc_ai_test_record_usage_service', { p_operation_id: requestId, p_model: geminiModel,
              p_prompt_tokens: usageSnapshot.promptTokens, p_output_tokens: usageSnapshot.outputTokens,
              p_total_tokens: usageSnapshot.totalTokens }, new AbortController().signal, 3000);
          } catch { /* Retain the conservative reservation; never retry inference. */ }
        };
        void runInBackground(recordUsage());
      }
    }
    // A validated answer may finish after the phone disconnects. SQL still
    // checks explicit cancellation, ownership, source revision and lease.
    if (schemaVersion === NEED_FACT_SCHEMA_V2) {
      let builtTaxonomy: any = null;
      let classificationService: string | null = null;
      let categoryPresent = false;
      let unchangedClassificationInput = false;
      let classificationTechnicalMessage = '';
      if (singlePassActive && aiTurn.intentAllowsChanges && !aiTurn.geographyRejected && ['ALLOW','CLARIFY'].includes(aiTurn.safety)) {
        const turnProposals = aiTurn.proposals ?? [];
        const fact = (key: string) => activeFacts.find((f: any) => f.fact_key === key && f.status !== 'UNKNOWN')?.fact_value;
        const effectiveFact = (key: string) => turnProposals.find((p: any) => p.key === key)?.value ?? fact(key);
        const effCategory = effectiveFact('need.category');
        categoryPresent = typeof effCategory === 'string' && effCategory.trim().length >= 3;
        // A stored technical ID (older turns) is not classification input; the
        // reply asks for the work in plain words and the reminder asks the model.
        classificationService = humanServiceLabel(effCategory);
        if (classificationService && !fullCatalog?.verifiedComplete)
          classificationTechnicalMessage = 'Provera usluge trenutno nije dostupna. Ne morate ponavljati opis posla.';
        const priorCategory = fact('need.category');
        const effGeo = effectiveFact('need.task_geography') as any;
        const effHandoff = effectiveFact('need.handoff');
        const priorFingerprint=taskClassificationFingerprint({service:priorCategory,
          mode:taskTaxonomyMode(fact('need.task_geography')),handoff:fact('need.handoff')});
        const effectiveFingerprint=taskClassificationFingerprint({service:effCategory,
          mode:taskTaxonomyMode(effGeo),handoff:effHandoff});
        // ROOT MASTER 09.12.2026: a reworded description is not a new classification (the SQL digest no longer
        // holds it either). A real change of work is Gemini's call: a new decision or a new need.category.
        const typedTextChanged=Boolean(fullCatalog?.typedEnvelope) && priorCategory!==effCategory;
        const classificationInputChanged=effectiveFingerprint!==null && (effectiveFingerprint!==priorFingerprint || typedTextChanged);
        unchangedClassificationInput = priorFingerprint !== null && effectiveFingerprint === priorFingerprint && !typedTextChanged;

        const effMode = taskTaxonomyMode(effGeo);
        const effModes = effMode==='BOTH' ? ['ON_SITE','REMOTE'] : effMode ? [effMode] : [];
        let effectiveDecisions = taxonomyDecisions;
        // An exact label can resolve the first identity or an unchanged scope.
        // It is not a new semantic decision when existing work/mode/handoff changed.
        const exactReuseAllowed = !pendingClarificationHint && (priorFingerprint === null || unchangedClassificationInput);
        if (!fullCatalog?.typedEnvelope && effectiveDecisions.length === 0 && exactReuseAllowed && classificationService && effMode && fullCatalog?.verifiedComplete) {
          const { leaf: matchingLeaf, ambiguous } = needCatalogIdentity(fullCatalog, classificationService);
          if (ambiguous)
            classificationTechnicalMessage = 'Hvala. Vrstu posla još proveravamo; ne morate ništa da ponavljate.';
          if (matchingLeaf) {
            effectiveDecisions = effModes.map(mode => ({
              service: classificationService,
              mode,
              action: matchingLeaf.modes?.includes(mode) ? 'REUSE_EXISTING' : 'EXTEND_MODE',
              categoryId: matchingLeaf.categoryId,
              parentId: '',
              proposedPath: [],
              ambiguityPrompt: '',
              reason: `Jednoznačno poklapanje naziva usluge „${classificationService}“ u katalogu.`,
            }));
          }
        }

        if (classificationInputChanged || Boolean(pendingClarificationHint) || effectiveDecisions.length > 0) {
          // A missing geography is not evidence of on-site execution. The
          // classifier runs when the conversation has a typed execution mode.
          if (classificationService && effMode) {
            // Local validation of the already paid response; no background provider.
            builtTaxonomy = await measureAiPhase('NEED_TAXONOMY_VALIDATE', () => buildFullTreeTaxonomyProposals({
              suppliedCatalog: fullCatalog,
              suppliedDecisions: effectiveDecisions,
              items: effModes.map(mode => ({ service: classificationService, mode, handoff: mode==='REMOTE'?effHandoff:undefined })),
              conversationId,
              // Completion persists one USER and one ASSISTANT message.
              draftRevision: taskDraftRevision + 2,
            })).catch(() => null);
            if (!fullCatalog?.typedEnvelope && effMode==='BOTH' && builtTaxonomy && !needMixedPlanIdentity(builtTaxonomy.proposals)) {
              builtTaxonomy = {...builtTaxonomy, proposals:[]};
              classificationTechnicalMessage = 'Povezivanje oba načina rada još nije potvrđeno. Ne morate ponavljati opis posla.';
            }
          }
        }
      }
      const taxonomyPlan = singlePassCapturePlan(builtTaxonomy, fullCatalog);
      // An unchanged fingerprint is not proof that an earlier classification succeeded.
      // Only an independent acknowledgement may pass without a plan. REVIEW still
      // requires the existing catalog/review authority; no readiness shortcut.
      if (categoryPresent && !locationContext)
        aiTurn = withUnresolvedSinglePassReply(aiTurn, builtTaxonomy, taxonomyPlan, classificationService ?? '', classificationTechnicalMessage, {
          allowOrdinaryNeedAcknowledgement: unchangedClassificationInput && !pendingClarificationHint && !taxonomyPlan && !builtTaxonomy,
          stateReply: aiTurn.nextStep,
        });
      if (builtTaxonomy?.proposals?.length && !taxonomyPlan) console.info('NEED_TAXONOMY_HINT_CAPTURE', 'PAYLOAD_UNAVAILABLE');
      // Paired SQL/Edge promotion is required. Never fall back to a split write
      // or run Gemini again when the atomic RPC is absent or its ACK is lost.
      const completionRpc = taxonomyPlan
        ? (locationContext ? 'rpc_ai_complete_need_location_turn_with_first_plan_service' : 'rpc_ai_complete_need_turn_with_first_plan_service')
        : (locationContext ? 'rpc_ai_complete_need_location_turn_v1_service' : 'rpc_ai_complete_need_turn_v2_service');
      const completionArgs = { ...identityArgs(), p_attempt_id: attemptId,
        // Claim and completion use the same canonical photo placeholder/text.
        p_user_message: effectiveUserMessage, p_assistant_message: aiTurn.assistantMessage, p_safety: aiTurn.safety, p_proposals: needTurnPersistenceProposals(aiTurn),
        ...(locationContext ? { p_location_context: locationContext, p_location_action: aiTurn.locationAction } : {}),
        ...(taxonomyPlan ? { p_taxonomy_plan: taxonomyPlan } : {}) };
      const decodeCompletion = (envelope: unknown) => {
        const data = taxonomyPlan ? singlePassCompletion(envelope) : envelope;
        const turn = locationContext ? data?.turn : data;
        if (!validTurn(turn, conversationId, requestId) || turn.turnId !== claimedTurnId
          || locationContext && !validLocationEnvelope(data, locationContext, value => validTurn(value, conversationId, requestId)))
          throw new Error('AI_TURN_RECEIPT_INVALID');
        if (turn.state === 'SUCCEEDED' && (turn.receipt.proposedCount !== aiTurn.proposals.length || turn.receipt.safety !== aiTurn.safety))
          throw new Error('AI_TURN_RECEIPT_INVALID');
        if (locationContext && turn.state === 'SUCCEEDED' && data.location.action !== aiTurn.locationAction)
          throw new Error('AI_TURN_RECEIPT_INVALID');
        return data;
      };
      const completion = await measureAiPhase('NEED_COMPLETE', async () => {
        if (taxonomyPlan) return completeFirstPlan({ rpc, writer: completionRpc, args: completionArgs, decode: decodeCompletion });
        const result = await rpc(completionRpc, completionArgs, new AbortController().signal);
        if (!result.ok) throw new Error('AI_TURN_RECEIPT_INVALID');
        return decodeCompletion(result.data);
      });
      const completed = locationContext ? completion.turn : completion;
      if (completed.state === 'SUCCEEDED') completedIntentHint = conversationIntentHint(aiTurn.intentDecision, aiTurn.safety, 'NEED');
      if (completed.state === 'SUCCEEDED' && aiTurn.intentAllowsChanges && pendingClarificationHint?.service) {
          // Consumption belongs to the confirmed turn, not the classifier's budget.
          const consumeSignal = new AbortController().signal;
          void runInBackground(persistConsumeClarificationHint(
            (name: string, args: Record<string, unknown>, sig?: AbortSignal, t?: number) => rpc(name, args, sig ?? consumeSignal, t ?? 2500),
            conversationId, taskDraftRevision, pendingClarificationHint.service));
      }
      if (completed.state === 'SUCCEEDED' && builtTaxonomy?.clarifications?.length) {
        // A question is advisory; accepted classification is already stored
        // atomically. This optional hint cannot certify or block completion.
        const hintSignal = new AbortController().signal;
        void runInBackground(Promise.all(builtTaxonomy.clarifications.slice(0,1).map((hint: any) =>
          persistClarificationHint((name: string, args: Record<string, unknown>, sig?: AbortSignal, t?: number) =>
            rpc(name, args, sig ?? hintSignal, t ?? 2500), hint).then(stored => {
              if (!stored) { try { console.warn('NEED_TAXONOMY_HINT_STORE', 'UNAVAILABLE'); } catch { /* Nonfatal diagnostics. */ } }
            }))));
      }
      // Only opted-in clients saw provisional prose; the authoritative turn receipt
      // follows semantic checks and exact SQL completion and replaces it.
      return locationContext ? response(completed.state === 'SUCCEEDED' ? 200 : completed.state === 'PROCESSING' ? 202 : 409, completion) : turnResponse(completed);
    }
    // Existing LEGACY_TEXT_V1 path remains isolated. V2 never calls this writer.
    const result = await rpc('rpc_ai_apply_legacy_need_turn_service', { p_account_id: accountId, p_conversation_id: conversationId,
      p_user_message: text, p_assistant_message: aiTurn.assistantMessage, p_safety: aiTurn.safety, p_proposals: aiTurn.proposals }, signal);
    if (!result.ok) throw new Error('AI_LEGACY_PERSIST_FAILED');
    const proposedCount = Number(result.data?.proposedCount ?? result.data?.proposed_count ?? aiTurn.proposals.length);
    return response(200, { predlozeno: Number.isFinite(proposedCount) ? Math.max(0, Math.trunc(proposedCount)) : aiTurn.proposals.length,
      assistantMessage: aiTurn.assistantMessage, safety: aiTurn.safety, blocked: aiTurn.safety === 'BLOCK', schemaVersion, provider });
    };
    if (!wantsStream) {
      const work = execute(); void runInBackground(work); return await work;
    }
    detachedRelease = true;
    const abort = new AbortController(), abortFromRequest = () => abort.abort();
    req.signal.addEventListener('abort', abortFromRequest, { once: true });
    if (req.signal.aborted) abort.abort();
    let closed = false;
    const stream = new ReadableStream({
      async start(controller) {
        let sequence = 0;
        const recordStreamDelivery = createAiFirstTextRecorder('NEED', requestStartedAt, 'STREAM_DELIVERY');
        const emit = (event: Record<string, unknown>) => {
          if (closed || abort.signal.aborted) return;
          controller.enqueue(new TextEncoder().encode('data: ' + JSON.stringify({
            conversationId, clientRequestId: requestId, turnId: claimedTurnId, attemptId, sequence: ++sequence, ...event,
          }) + '\n\n'));
          if (event.kind === 'text_delta') recordStreamDelivery(event.text);
        };
        emit({ kind: 'accepted' });
        // Provisional text is display-only: never persisted, suppressed for
        // money/address/completion claims, and always replaced by `final`.
        const recordFirstText = createAiFirstTextRecorder('NEED', requestStartedAt);
        const relay = createProvisionalTextRelay({
          enabled: wantsProvisional, said: provisionalUserEvidence(history,effectiveUserMessage),
          current: () => !closed && !abort.signal.aborted, recordFirstText,
          emit: text => emit({ kind: 'text_delta', text, provisional: true }),
        });
        try {
          const work = execute(relay.onText, abort.signal, relay.onTextComplete);
          void runInBackground(work);
          const result = await work;
          const data = await result.json();
          if (result.ok && validTurn(data, conversationId, requestId) && data.state === 'SUCCEEDED') emit({ kind: 'final', turn: data,
            ...(wantsIntent && completedIntentHint ? { conversationIntent: completedIntentHint } : {}) });
          else emit({ kind: 'safe_error', code: availabilityDiagnostics && result.status === 503 && data?.code === AI_CREDITS_UNAVAILABLE ? AI_CREDITS_UNAVAILABLE : 'AI_TURN_NOT_CONFIRMED' });
        } catch {
          await retireAttempt();
          emit({ kind: 'safe_error', code: 'AI_TURN_NOT_CONFIRMED' });
        } finally {
          if (!closed) { closed = true; controller.close(); }
          abort.abort(); req.signal.removeEventListener('abort', abortFromRequest); release();
        }
      },
      cancel() { closed = true; abort.abort(); },
    });
    return new Response(stream, { headers: { ...corsHeaders, 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store', 'X-Accel-Buffering': 'no' } });
  } catch {
    await retireAttempt();
    return response(502, { code: 'AI_TURN_NOT_CONFIRMED', message: 'Potvrda nije stigla. Proverite ishod poruke pre nastavka.' });
  } finally { if (!detachedRelease) release(); }
});
