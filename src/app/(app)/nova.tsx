import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { router, useFocusEffect, useLocalSearchParams } from 'expo-router';
import { AppState } from 'react-native';

import type { AiNeedTurnRecovery, AiNeedTurnStatus, AiNeedV2Conversation } from '../../contracts/aiNeedV2';
import { aiNeedV2Izvor } from '../../data';
import { aiTaskReviewClientService, type AiTaskReviewEnvelope } from '../../data/aiTaskReviewClientService';
import { aiTurnIntentJournal } from '../../data/aiTurnIntentJournal';
import type { AiPreparedRecovery } from '../../data/aiPreparedRecovery';
import { isExplicitWorkerOffer } from '../../data/aiRoleOfferConfirmation';
import { stageRoleHandoffText, takeRoleHandoffText } from '../../data/aiRoleHandoff.mjs';
import { oppositeInterviewDomain, type AiConversationIntent, type AiRoleSuggestion } from '../../contracts/aiConversationIntent';
import { locationDialogueEnabled, resolveLocationDialogue } from '../../data/locationDialogueClientService';
import type { LocationDialogueRequest } from '../../contracts/locationDialogue';
import type { LocationReplyLease, LocationReplyPrompt } from '../../ui/location/ConversationPointAsk';
import { rememberIntakeReviewReturn, retireIntakeReviewReturn, type IntakeReviewReturn } from '../../data/intakeReviewReturn';
import type { Ishod } from '../../data/ports';
import { uuid } from '../../data/serverReceipt';
import { takeAiCorrection, type AiCorrectionIntent } from '../../data/aiCorrectionIntent';
import { useOwnedEditor } from '../../hooks/useOwnedEditor';
import { noviUuidZahtevId } from '../../lib/idempotencija';
import { attempt, settle } from '../../lib/settle';
import { sesijaSada, useSesija } from '../../store/sesija';


import { IntakePresentation, IntakeUnavailable } from '../../ui/v2/IntakePresentation';
import type { IntakeTurnRole } from '../../ui/v2/intakeLocationOrder';
import { SEND_UNCONFIRMED_CODE, conversationErrorLine } from '../../features/ai/intake/aiDownLine';
import { taskReadinessKey, taskReadyToPrepare, taskReviewPreparationMessage, taskReviewReady } from '../../features/ai/intake/intakeReviewReadiness';
import { useHoldToTalk } from '../../features/voice/useHoldToTalk';
import { useConfirmSheet } from '../../ui/system/ConfirmSheet';
import { tick } from '../../ui/system/haptics';
import { UNCERTAIN_ABOUT } from '../../ui/system/outcomeCopy';
import type { PhotoSource } from '../../features/media/nativePhotoPicker';
import { useTaskPhotoUploads } from '../../ui/media/useTaskPhotoUploads';
import { useSyncRef } from '../../hooks/useSyncRef';

type IntakeSnapshot = { conversation: AiNeedV2Conversation; turn: AiNeedTurnStatus | null; recovery: AiNeedTurnRecovery | null;
  readyReview?: AiTaskReviewEnvelope | null; reviewPreparationProblem?: string | null; publicationPending?: boolean;
  preparedRecovery?: AiPreparedRecovery | null };
type SubmittedDraft = { value: string; revision: number };
type PendingTurn = { id: string; body: string | null; submittedDraft: SubmittedDraft | null; locationContext?: LocationDialogueRequest['locationContext']; image?: { base64: string; mimeType: string } };

export default function NovaPotrebaV2() {
  const params = useLocalSearchParams<{ conversationId?: string | string[]; entryKey?: string | string[]; aiCorrection?: string | string[]; handoffToken?: string | string[] }>();
  const { user, accountRevision } = useSesija();
  const resumeId = typeof params.conversationId === 'string' ? params.conversationId : undefined;
  const entryKey = typeof params.entryKey === 'string' ? params.entryKey : undefined;
  const handoffToken = typeof params.handoffToken === 'string' ? params.handoffToken : undefined;
  const invalidRoute = (params.conversationId !== undefined && (!resumeId || !uuid(resumeId)))
    || (params.entryKey !== undefined && (!entryKey || !uuid(entryKey)))
    || (params.handoffToken !== undefined && !handoffToken)
;
  return <OwnedIntake key={`${user?.id ?? ''}:${accountRevision}:${resumeId ?? ''}:${entryKey ?? ''}:${handoffToken ?? ''}:${invalidRoute}`}
    resumeId={resumeId} entryKey={entryKey} invalidRoute={invalidRoute} correctionToken={params.aiCorrection} handoffToken={handoffToken} />;
}

/** A conversation that has not been started. It is never sent anywhere and never read back. */
const BLANK: AiNeedV2Conversation = { conversationId: '', schemaVersion: 'NEED_FACT_V2', status: 'OPEN',
  messages: [], facts: [], safety: 'ALLOW',
  review: { conversationId: '', schemaVersion: 'NEED_FACT_V2', boundNeedId: null, canSaveDraft: false, missingRequired: [], facts: [] } };

function OwnedIntake({ resumeId, entryKey, invalidRoute, correctionToken, handoffToken }: { resumeId?: string; entryKey?: string; invalidRoute: boolean; correctionToken?: unknown; handoffToken?: string }) {
  const { user, accountRevision } = useSesija(), accountId = user?.id;
  const [openRequestId] = useState(noviUuidZahtevId);
  const conversation = useRef<string | null>(resumeId ?? null);
  // WI-40: a ref that a render must reflect has a state mirror written by the same helper, so handlers keep the
  // live ref and the render reads only state.
  const request = useRef<PendingTurn | null>(null), abandoning = useRef(false);
  const [pending, setPendingShown] = useState<PendingTurn | null>(null);
  const [abandoningShown, setAbandoningShown] = useState(false);
  const setRequest = useCallback((next: PendingTurn | null) => { request.current = next; setPendingShown(next); }, []);
  const setAbandoning = useCallback((next: boolean) => { abandoning.current = next; setAbandoningShown(next); }, []);
  const roleOfferPrompted = useRef<string | null>(null);
  const preparedReview = useRef<{ key: string; review: AiTaskReviewEnvelope } | null>(null);
  // The data layer's sentence for the last send it could not prove delivered: the status line says that once (`conversationErrorLine`).
  const unconfirmedSend = useRef<string | null>(null);
  const [unconfirmedShown, setUnconfirmedShown] = useState<string | null>(null);
  const setUnconfirmedSend = useCallback((next: string | null) => { unconfirmedSend.current = next; setUnconfirmedShown(next); }, []);
  const dialogueEnabled = locationDialogueEnabled();
  const locationPrompt = useRef<LocationReplyPrompt | null>(null);
  const locationFlight = useRef<LocationReplyLease | null>(null);
  const [locationFlying, setLocationFlying] = useState(false);
  const setLocationFlight = useCallback((next: LocationReplyLease | null) => { locationFlight.current = next; setLocationFlying(next !== null); }, []);
  // What each answer did with the location: only drawn, never read by a handler, so it is plain state.
  const [turnRoles, setTurnRoles] = useState<Record<string, IntakeTurnRole>>({});
  const recordTurnRole = useCallback((messageId: string, role: IntakeTurnRole) => {
    setTurnRoles(roles => roles[messageId] === role ? roles : { ...roles, [messageId]: role });
  }, []);
  const speechPrompt = useRef<{ generation: number; lease: LocationReplyLease | null; blocked: boolean } | null>(null);
  const registerLocationPrompt = useCallback((prompt: LocationReplyPrompt | null) => { locationPrompt.current = prompt; }, []);
  const retireLocation = useCallback(() => {
    speechPrompt.current?.lease?.cancel(); speechPrompt.current = null;
    locationFlight.current?.cancel(); setLocationFlight(null);
  }, [setLocationFlight]);

  const [unos, setUnos] = useState('');
  const [roleSuggestion, setRoleSuggestion] = useState<AiRoleSuggestion | null>(null);
  const [correction, setCorrection] = useState<AiCorrectionIntent | null>(null);
  const [retainedLocationSpeech, setRetainedLocationSpeech] = useState<string | null>(null);
  const draftText = useRef(unos); useSyncRef(draftText, unos);
  const draftRevision = useRef(0);
  useEffect(() => {
    if (!handoffToken || resumeId) return;
    const transferred = takeRoleHandoffText('NEED', handoffToken);
    if (transferred === null) return;
    draftRevision.current += 1;
    draftText.current = transferred;
    setUnos(transferred);
  }, [handoffToken, resumeId]);
  const [recoveryConversation, setRecoveryConversation] = useState<string | null>(null);
  const [corruptLocalIntent, setCorruptLocalIntent] = useState(false);
  const [streamingText, setStreamingText] = useState('');
  // Declared before the focus cleanup that clears it (WI-40: no use before declaration).
  const [photoSourceAfterOpen, setPhotoSourceAfterOpen] = useState<PhotoSource | null>(null);
  const [resumeIssue, setResumeIssue] = useState<{ conversationId: string; clientRequestId: string; message: string } | null>(null);
  const preparedFlight = useRef<object | null>(null);
  const streamAbort = useRef<AbortController | null>(null);
  // The send command that is running right now, if any. While it runs its outcome is not unknown, it is not here yet:
  // the owned editor is busy with exactly this command, and only once it settles may the screen say what is uncertain.
  const sendFlight = useRef<object | null>(null);
  const [sendingFlight, setSendingFlight] = useState(false);
  const setSendFlight = useCallback((next: object | null) => { sendFlight.current = next; setSendingFlight(next !== null); }, []);
  const focus = useRef<object | null>(null), navigating = useRef(false);
  const [renderedFocus, setRenderedFocus] = useState<object | null>(null), [navigatingShown, setNavigatingShown] = useState(false);
  useEffect(() => {
    const subscription = AppState.addEventListener('change', state => {
      if (state === 'active') return;
      const hadContext = !!locationFlight.current;
      retireLocation();
      if (hadContext || preparedFlight.current) streamAbort.current?.abort();
    });
    return () => subscription.remove();
  }, [retireLocation]);

  const reviewReturn = useRef<IntakeReviewReturn | null>(null);
  useEffect(() => () => retireIntakeReviewReturn(reviewReturn.current), []);
  const confirmation = useConfirmSheet(), retireConfirmation = confirmation.close;
  const [renderedForeground, setRenderedForeground] = useState<object | null>(() =>
    !AppState.currentState || AppState.currentState === 'active' ? {} : null);
  const restartOwner = useRef<object | null>(renderedForeground);
  useEffect(() => {
    const subscription = AppState.addEventListener('change', state => {
      if (state !== 'active') {
        if (restartOwner.current) { restartOwner.current = null; setRenderedForeground(null); }
        setRoleSuggestion(null);
        retireConfirmation();
      } else if (!restartOwner.current) { const owner = {}; restartOwner.current = owner; setRenderedForeground(owner); }
    });
    return () => { restartOwner.current = null; subscription.remove(); };
  }, [retireConfirmation]);
  useFocusEffect(useCallback(() => {
    const scope = {}; focus.current = scope; navigating.current = false; setRenderedFocus(scope); setNavigatingShown(false);
    preparedReview.current = null;
    // A completed return (including Android Back) cannot be reused by an older review route.
    retireIntakeReviewReturn(reviewReturn.current); reviewReturn.current = null;
    // Leaving retires an open question: its answer checks this focus and would do nothing any more.
    return () => { if (focus.current === scope) focus.current = null; setRenderedFocus(shown => shown === scope ? null : shown); retireLocation(); retireConfirmation(); setRoleSuggestion(null);
      streamAbort.current?.abort(); streamAbort.current = null; setStreamingText(''); setPhotoSourceAfterOpen(null); };
  }, [accountId, accountRevision, retireConfirmation]));
  const read = useCallback(async (confirmedTurn?: AiNeedTurnStatus): Promise<Ishod<IntakeSnapshot>> => {
    const scope = focus.current, presence = restartOwner.current;
    const current = () => scope !== null && scope === focus.current && presence !== null && presence === restartOwner.current && !!accountId
      && sesijaSada().user?.id === accountId && sesijaSada().accountRevision === accountRevision;
    const unavailable = (): Ishod<never> => ({ ok: false, kod: 'AI_INTAKE_UNAVAILABLE',
      poruka: 'Razgovor trenutno nije dostupan. Proverite vezu i učitajte ga ponovo.' });
    if (invalidRoute || !current()) return unavailable();
    // The whole read runs as one attempt: what it throws is decided below, as the catch did (WI-40: the compiler
    // cannot lower value blocks inside try).
    const owned = await attempt(async (): Promise<Ishod<IntakeSnapshot>> => {
      const stored = await aiTurnIntentJournal.load(accountId!);
      if (!current()) return unavailable();
      setCorruptLocalIntent(false);
      if (stored) {
        if (resumeId && resumeId !== stored.conversationId) {
          setRecoveryConversation(stored.conversationId);
          return { ok: false, kod: 'AI_OTHER_TURN_PENDING', poruka: 'Prethodna poruka možda nije stigla. Otvorite taj razgovor i proverite je.' };
        }
        if (conversation.current && conversation.current !== stored.conversationId) return unavailable();
        conversation.current = stored.conversationId;
        if (!request.current || request.current.id !== stored.clientRequestId)
          setRequest({ id: stored.clientRequestId, body: null, submittedDraft: null });
      }
      // Opening the screen used to open a row: 38 of 62 conversations had no message in them, one
      // for every time someone looked and left. Merely viewing still creates nothing.
      // The first send, or an explicit permitted speech gesture, opens the owned conversation.
      if (!conversation.current) return { ok: true, podatak: { conversation: BLANK, turn: null, recovery: null } };
      const id = conversation.current;
      const pending = request.current;
      let turn: AiNeedTurnStatus | null = null;
      let recovery: AiNeedTurnRecovery | null = null;
      // An exact decoded completion already proves success. Still read the
      // canonical conversation below; recover only missing/nonterminal receipts.
      if (pending && confirmedTurn?.state === 'SUCCEEDED' && confirmedTurn.conversationId === id
        && confirmedTurn.clientRequestId === pending.id) turn = confirmedTurn;
      else if (pending) {
        const status = await aiNeedV2Izvor.recoverTurn(id, pending.id);
        if (!current()) return unavailable();
        if (!status.ok) {
          // An authenticated server read has proved that the old owned conversation was
          // deleted (e.g. DEV cleanup). A new task may retire ONLY its exact orphaned
          // local UUID journal, not a timed-out or still-processing send. Resuming a
          // named conversation never silently changes its identity.
          if (status.kod === 'CONVERSATION_NOT_FOUND' && !resumeId && stored
              && stored.conversationId === id && stored.clientRequestId === pending.id) {
            await aiTurnIntentJournal.clear(stored);
            if (!current()) return unavailable();
            if (conversation.current === id && request.current?.id === pending.id) {
              conversation.current = null;
              setRequest(null);
              return { ok: true, podatak: { conversation: BLANK, turn: null, recovery: null } };
            }
            return unavailable();
          }
          return status;
        }
        recovery = status.podatak; turn = recovery.turn;
      }
      const next = await aiNeedV2Izvor.loadConversation(id);
      if (!current() || !next || next.conversationId !== id) return unavailable();
      // A canonical OPEN read settles an earlier abandon attempt without
      // discarding the typed draft. An unavailable read keeps that attempt
      // unresolved and blocks a second command until the person checks again.
      if (abandoning.current && next.status === 'OPEN') setAbandoning(false);
      // Persisted FAILED after dispatch is terminal: SQL cannot reclaim this key
      // or complete a late attempt. PROCESSING (including expired) stays unknown.
      const terminalFailure = turn?.state === 'FAILED' && recovery?.providerDispatched && !turn.retryAllowed;
      if (pending && (recovery?.cancelled || turn?.state === 'SUCCEEDED' || terminalFailure || next.status === 'ABANDONED')) {
        await aiTurnIntentJournal.clear({ accountId: accountId!, conversationId: id, clientRequestId: pending.id });
        if (!current()) return unavailable();
        if (request.current?.id === pending.id) {
          setRequest(null);
          // Only a typed Send owns this exact draft revision. Speech and restored IDs own none;
          // retries keep the original ownership, and later edits survive successful readback.
          const submittedDraft = pending.submittedDraft;
          // Contextual held speech has no typed-draft owner. Retain its words on a terminal failure/cancel instead of
          // losing them when the receipt retires the journal. It is restored only by an explicit user action.
          if (pending.locationContext && !submittedDraft && pending.body && (terminalFailure || recovery?.cancelled))
            setRetainedLocationSpeech(pending.body);
          if (turn?.state === 'SUCCEEDED') {
            setCorrection(null);
            if (submittedDraft) setUnos(value => draftRevision.current === submittedDraft.revision && value === submittedDraft.value ? '' : value);
          }
        }
      }
      // A cold journal owns IDs, never the original text. A capability read may
      // offer explicit server-snapshot recovery, but cannot itself call Gemini.
      let preparedRecovery: AiPreparedRecovery | null = null;
      if (pending?.body === null && request.current === pending && next.status === 'OPEN'
        && recovery?.conversationStatus === 'OPEN' && !recovery.providerDispatched && !recovery.cancelled
        && turn?.state === 'PROCESSING') {
        try {
          const prepared = await aiNeedV2Izvor.checkPrepared(id, pending.id);
          if (!current()) return unavailable();
          if (prepared.ok) preparedRecovery = prepared.podatak;
        } catch { /* Older/offline servers keep the existing read-only recovery path. */ }
        if (!current()) return unavailable();
      }
      let readyReview: AiTaskReviewEnvelope | null = null, reviewPreparationProblem: string | null = null, publicationPending = false;
      // Prepare an immutable server review only once the business facts and map
      // are complete. This neither calls Gemini nor accepts/publishes the task.
      if (!request.current && taskReadyToPrepare(next)) {
        const key = taskReadinessKey(next), cached = preparedReview.current;
        if (cached?.key === key && taskReviewReady(cached.review, next)) readyReview = cached.review;
        else {
          preparedReview.current = null;
          // One attempt: a thrown read or prepare is "not available", a stale owner returns nothing (WI-40, no value block in try).
          type Reviewing = { stale: true } | { stale: false; ready: AiTaskReviewEnvelope | null; problem: string | null; publication: boolean };
          const reviewing = await attempt(async (): Promise<Reviewing> => {
            const latest = await aiTaskReviewClientService.readLatest(id);
            if (!current()) return { stale: true };
            if (!latest.ok) return { stale: false, ready: null, problem: 'Potvrda pregleda nije učitana. Proverite stanje; razgovor ostaje sačuvan.', publication: false };
            if (latest.podatak?.command) return { stale: false, ready: null, problem: null, publication: true };
            if (latest.podatak && taskReviewReady(latest.podatak.review, next)) {
              preparedReview.current = { key, review: latest.podatak.review };
              return { stale: false, ready: latest.podatak.review, problem: null, publication: false };
            }
            const prepared = await aiTaskReviewClientService.prepare({ conversationId: id,
              responseDeadline: latest.podatak?.review.responseDeadline ?? null });
            if (!current()) return { stale: true };
            if (prepared.ok && prepared.podatak.accountId === accountId && taskReviewReady(prepared.podatak, next)) {
              preparedReview.current = { key, review: prepared.podatak };
              return { stale: false, ready: prepared.podatak, problem: null, publication: false };
            }
            return { stale: false, ready: null, publication: false, problem: prepared.ok
              // A pending classification is a status, not proof that the
              // person needs to repeat an already known description.
              ? taskReviewPreparationMessage(prepared.podatak, next)
              : 'Priprema pregleda nije potvrđena. Proverite stanje; nije potrebno da ponavljate opis zadatka.' };
          });
          if (reviewing.threw) reviewPreparationProblem = 'Potvrda pregleda trenutno nije dostupna. Proverite vezu i stanje razgovora.';
          else if (reviewing.value.stale) return unavailable();
          else { readyReview = reviewing.value.ready; reviewPreparationProblem = reviewing.value.problem; publicationPending = reviewing.value.publication; }
          if (!current()) return unavailable();
        }
      } else preparedReview.current = null;
      setResumeIssue(null);
      return { ok: true, podatak: { conversation: next, turn, recovery, readyReview, reviewPreparationProblem, publicationPending, preparedRecovery } };
    });
    if (!owned.threw) return owned.value;
    const error = owned.error;
    if (error instanceof Error && error.message === 'AI_LOCAL_INTENT_INVALID' && current()) {
      setCorruptLocalIntent(true);
      return { ok: false, kod: 'AI_LOCAL_INTENT_INVALID', poruka: 'Lokalni zapis prethodnog slanja nije ispravan. Slanje je zaustavljeno dok ne izaberete oporavak.' };
    }
    return unavailable();
  }, [accountId, accountRevision, invalidRoute, openRequestId, resumeId, setRequest, setAbandoning]);
  const editor = useOwnedEditor(read);
  // The two controls offered at the worst moment - "Proverite ishod" and "Osvežite razgovor" - used to
  // unmount the whole thread and, if the re-read then failed, leave "Razgovor nije dostupan" where
  // the conversation had been. Every word looked deleted by the button meant to save them. This
  // component is keyed by account, revision, intent and conversation id, so what it remembers can
  // only ever belong to the conversation on screen.
  // Kept from the previous render as state, advanced during render only when it changes (WI-40).
  const [lastGood, setLastGood] = useState<AiNeedV2Conversation | null>(null);
  if (editor.data?.conversation && editor.data.conversation !== lastGood) setLastGood(editor.data.conversation);
  const stanje = editor.data?.conversation ?? lastGood, turn = editor.data?.turn ?? null;
  const razgovorId = stanje?.conversationId ?? null;
  useFocusEffect(useCallback(() => {
    if (!accountId || !razgovorId || stanje?.status !== 'OPEN') return;
    const next = takeAiCorrection(correctionToken, { accountId, accountRevision }, 'task', razgovorId);
    if (next) setCorrection(next);
  }, [correctionToken, accountId, accountRevision, razgovorId, stanje?.status]));
  const radi = editor.busy, greska = editor.error ?? (resumeIssue?.conversationId === razgovorId
    && resumeIssue.clientRequestId === pending?.id ? resumeIssue.message : null);
  const [, expireReview] = useState(0);
  useEffect(() => {
    const review = editor.data?.readyReview;
    if (!review) return;
    const fixed = review.publicProjection.some(fact => fact.key === 'need.schedule_kind' && fact.value === 'FIXED_WINDOW');
    const startsAt = review.publicProjection.find(fact => fact.key === 'need.starts_at')?.value;
    const start = fixed && typeof startsAt === 'string' ? Date.parse(startsAt) : Infinity;
    const delay = Math.min(Date.parse(review.expiresAt), Number.isFinite(start) ? start : Infinity) - Date.now();
    if (!(delay > 0)) return;
    const timer = setTimeout(() => expireReview(value => value + 1), delay + 1);
    return () => clearTimeout(timer);
  }, [editor.data?.readyReview]);
  // A command that fails ticks once with the failure pattern (haptics rule R5); the same words showing again do not tick twice.
  const failed = useRef<string | null>(null);
  useEffect(() => { if (greska && greska !== failed.current) tick('error'); failed.current = greska; }, [greska]);
  // The draft's photos (the conversation's "+"): the task photo screen's own upload path and journal, bound to this conversation.
  const photos = useTaskPhotoUploads(razgovorId || null);
  // A source chosen before the conversation existed waits here until opening it is confirmed and its photos are read.
  const view = useMemo(() => ({}), [editor.data]), currentView = useRef(view);
  useSyncRef(currentView, view);
  const isCurrent = () => renderedFocus !== null && focus.current === renderedFocus && currentView.current === view
    && renderedForeground !== null && restartOwner.current === renderedForeground
    && !!accountId && sesijaSada().user?.id === accountId && sesijaSada().accountRevision === accountRevision;
  const canAct = () => isCurrent() && !navigating.current && editor.loaded && !editor.loading && !editor.busy && !editor.uncertain && !!stanje;
  // The same answers for this render, from state alone (this render's session is useSesija's). Handlers still ask
  // `isCurrent`/`canAct`, which read the live refs and session at the moment of the press.
  const shownCurrent = renderedFocus !== null && renderedForeground !== null && !!accountId;
  const actable = shownCurrent && !navigatingShown && editor.loaded && !editor.loading && !editor.busy && !editor.uncertain && !!stanje;
  const navigate = (action: () => void) => { if (!isCurrent() || navigating.current) return;
    navigating.current = true; setNavigatingShown(true); voice.controller.cancel('navigation'); action(); };
  const back = () => navigate(() => router.canGoBack() ? router.back() : router.replace('/potrebe'));
  const knownRetry = !!pending?.body && (!pending.locationContext || dialogueEnabled) && turn?.clientRequestId === pending.id && turn.retryAllowed;
  const writable = stanje?.status === 'OPEN' && stanje.safety !== 'BLOCK' && !abandoningShown;
  const canSubmit = shownCurrent && writable && editor.loaded && !editor.loading && !radi && !editor.uncertain && (!pending || knownRetry);
  const prepared = editor.data?.preparedRecovery;
  const preparedAvailable = !!pending && pending.body === null && prepared?.canResume === true && prepared.state === 'PREPARED'
    && prepared.conversationId === razgovorId && prepared.clientRequestId === pending.id
    && editor.data?.recovery?.providerDispatched === false && turn?.state === 'PROCESSING';

  const currentRoleSuggestion = roleSuggestion && stanje?.status === 'OPEN' && stanje.safety !== 'BLOCK' && stanje.safety !== 'REVIEW'
    && roleSuggestion.conversationId === razgovorId && stanje.messages.at(-1)?.id === roleSuggestion.assistantMessageId
    ? roleSuggestion : null;
  const openSuggestedWorker = () => {
    if (!canAct() || !writable || !currentRoleSuggestion || !accountId || request.current
      || !renderedForeground || restartOwner.current !== renderedForeground
      || voice.controller.getSnapshot().phase !== 'IDLE') return;
    const lastUserText = [...(stanje?.messages ?? [])].reverse().find(message => !message.fromAi)?.body ?? '';
    const transferText = draftText.current.trim() ? draftText.current : lastUserText;
    const handoffToken = transferText.trim() ? stageRoleHandoffText('WORKER', transferText) : null;
    if (transferText.trim() && !handoffToken) return;
    navigate(() => router.push({ pathname: '/profil/razgovor',
      params: { entryKey: noviUuidZahtevId(), ...(handoffToken ? { handoffToken } : {}) } }));
  };

  const submitTurn = async (body: string, submittedDraft: SubmittedDraft | null = null, pointLease: LocationReplyLease | null = null, image?: { base64: string; mimeType: string }) => {
    if (!canAct() || !canSubmit || (!body && !image) || (pointLease && !pointLease.isCurrent())) { pointLease?.cancel(); return; }
    setRoleSuggestion(null);
    // A clear worker offer does not belong in task intake. Ask before opening Worker;
    // only the user's exact text is staged as a one-use draft, never sent automatically.
    // An ambiguous mixed need/offer is left to the AI; the user can cancel and send as a task.
    if (!pointLease && !image && !request.current && roleOfferPrompted.current !== body && isExplicitWorkerOffer(body)) {
      roleOfferPrompted.current = body;
      confirmation.ask({
        title: 'Želite da ponudite svoje usluge?',
        message: 'Za ponudu svojih usluga koristite razgovor za radni profil. Prenosi se samo Vaša poruka kao nacrt; istorija razgovora i podaci profila se ne prenose. Ništa se ne šalje dok Vi ne pritisnete Pošalji.',
        cancelLabel: 'Ipak napravite zadatak',
        confirmLabel: 'Otvorite radni profil',
        onConfirm: () => {
          if (!canAct() || request.current || !accountId || !renderedForeground || restartOwner.current !== renderedForeground
            || voice.controller.getSnapshot().phase !== 'IDLE') return;
          const handoffToken = stageRoleHandoffText('WORKER', body);
          if (!handoffToken) return;
          navigate(() => router.push({ pathname: '/profil/razgovor',
            params: { entryKey: noviUuidZahtevId(), handoffToken } }));
        },
      });
      return;
    }
    // Context remains attached to the original request key, including in-memory safe retries. A restored journal id
    // has no context/lease and can only recover its receipt; it cannot replay a confirmation against a new map.
    setLocationFlight(pointLease);
    // Marked inside the admitted command only: a retained second tap that the editor refuses must not clear the first one.
    const flight = {};
    await settle(() => editor.save(async () => {
      setSendFlight(flight);
      // The first word is what makes the conversation exist. `openRequestId` is fixed for this
      // screen, so a second tap or a retry asks for the same conversation rather than another one.
      const command: PendingTurn = request.current ?? { id: noviUuidZahtevId(), body, submittedDraft, image,
        ...(pointLease ? { locationContext: pointLease.context } : {}) };
      setRequest(command);
      let id = conversation.current;
      if (!id) {
        const opened = await aiNeedV2Izvor.openConversation(openRequestId);
        if (!isCurrent()) return { ok: false, kod: 'AI_INTAKE_CHANGED', poruka: 'Ponovo otvorite razgovor.' };
        if (!opened.ok) {
          if (request.current === command) setRequest(null);
          return opened;
        }
        conversation.current = id = opened.podatak.conversationId;
      }
      try {
        await aiTurnIntentJournal.save({ accountId: accountId!, conversationId: id, clientRequestId: command.id });
      } catch {
        return { ok: false, kod: 'AI_LOCAL_INTENT_NOT_SAVED', poruka: 'Poruka nije poslata. Pokušajte ponovo.' };
      }
      // Backgrounding retires this command even while storage is pending, before an HTTP abort
      // controller exists. Returning to the foreground cannot revive it or a map confirmation.
      if (!isCurrent() || (!command.body && !command.image) || (pointLease && !pointLease.isCurrent()))
        return { ok: false, kod: 'AI_INTAKE_CHANGED', poruka: 'Ponovo otvorite razgovor.' };
      const abort = new AbortController(); streamAbort.current?.abort(); streamAbort.current = abort;
      const presence = restartOwner.current;
      const semanticHint: { value: AiConversationIntent | null } = { value: null };
      setStreamingText('');
      // settle = try/finally the compiler can lower (WI-40).
      const result = await settle(async () => {
        let result: Ishod<AiNeedTurnStatus>;
        if (command.locationContext) {
          const resolved = await resolveLocationDialogue({ mode: 'locationReply', conversationId: id,
            text: command.body ?? '', clientRequestId: command.id, locationContext: command.locationContext }, {
            signal: abort.signal, isCurrent: () => isCurrent() && request.current === command && !abort.signal.aborted,
          });
          if (!resolved.ok) result = resolved;
          else {
            result = { ok: true, podatak: resolved.podatak.turn };
            if (resolved.podatak.turn.state === 'SUCCEEDED' && resolved.podatak.location
              && isCurrent() && request.current === command && !abort.signal.aborted)
              recordTurnRole(resolved.podatak.turn.receipt.assistantMessageId, resolved.podatak.location.action);
            // A recovered/retried receipt without this live lease updates the conversation but never presses a map button.
            if (resolved.podatak.turn.state === 'SUCCEEDED' && resolved.podatak.location && pointLease
              && isCurrent() && request.current === command && !abort.signal.aborted && pointLease.isCurrent()) {
              await pointLease.apply(resolved.podatak.location);
            }
          }
        } else {
          // The answer can introduce a location AND ask the next question. Wait for its canonical facts before presenting it;
          // otherwise that next question flashes above the map. Worker-profile streaming has no such location phase.
          result = await aiNeedV2Izvor.sendMessage(
            id,
            command.body ?? '',
            command.id,
            {
              signal: abort.signal,
              onConversationIntent: intent => { semanticHint.value = intent; },
              onText: (delta) => {
                if (isCurrent() && !abort.signal.aborted) {
                  setStreamingText((prev) => prev + delta);
                }
              },
            },
            command.image,
          );
          if (result.ok && result.podatak.state === 'SUCCEEDED' && isCurrent() && request.current === command && !abort.signal.aborted)
            recordTurnRole(result.podatak.receipt.assistantMessageId, 'ordinary');
        }
        return result;
      }, () => {
        if (streamAbort.current === abort) streamAbort.current = null;
      });
      if (!isCurrent()) return { ok: false, kod: 'AI_INTAKE_CHANGED', poruka: 'Ponovo otvorite razgovor.' };
      setUnconfirmedSend(!result.ok && result.kod === SEND_UNCONFIRMED_CODE ? result.poruka : null);
      if (!result.ok) {
        // A refused/lost turn drops its provisional preview immediately; the
        // command and the user's text stay for the existing recovery path.
        setStreamingText('');
        // Android SSE can lose its terminal event even after the provider has committed
        // the exact turn. Reconcile ONLY that signed, account-owned request ID via the
        // existing read-only recovery path. Never resend or synthesize an AI answer.
        if (result.kod === SEND_UNCONFIRMED_CODE || result.kod === 'AI_SERVICE_UNAVAILABLE') {
          const checked = await read();
          if (isCurrent()) setStreamingText('');
          if (!isCurrent()) return { ok: false, kod: 'AI_INTAKE_CHANGED', poruka: 'Ponovo otvorite razgovor.' };
          if (checked.ok && (checked.podatak.turn?.state === 'SUCCEEDED'
            || checked.podatak.turn?.state === 'PROCESSING')) {
            setUnconfirmedSend(null);
            return checked;
          }
        }
        if (isCurrent()) setStreamingText('');
        return result;
      }
      const nextRead = await read(result.podatak);
      if (isCurrent() && presence && presence === restartOwner.current && !abort.signal.aborted && nextRead.ok
        && result.podatak.state === 'SUCCEEDED' && semanticHint.value
        && oppositeInterviewDomain(semanticHint.value, 'NEED') === 'WORKER' && command.body && !command.image) {
        const canonical = nextRead.podatak.conversation, receipt = result.podatak.receipt;
        const userMessage = canonical.messages.find(message => message.id === receipt.userMessageId);
        if (canonical.conversationId === id && canonical.safety !== 'BLOCK' && canonical.safety !== 'REVIEW'
          && userMessage && !userMessage.fromAi && userMessage.body.trim() === command.body.trim()
          && canonical.messages.at(-1)?.id === receipt.assistantMessageId && canonical.messages.at(-1)?.fromAi) {
          setRoleSuggestion({ text: command.body, conversationId: id, clientRequestId: command.id,
            turnId: result.podatak.turnId, assistantMessageId: receipt.assistantMessageId });
        }
      }
      if (isCurrent()) setStreamingText('');
      return nextRead;
    }), () => {
      if (sendFlight.current === flight) setSendFlight(null);
      pointLease?.cancel();
      if (locationFlight.current === pointLease) setLocationFlight(null);
    });
  };
  const resumePrepared = async () => {
    const command = request.current, id = razgovorId;
    if (!canAct() || !writable || !preparedAvailable || !id || !command || command !== pending
      || !renderedForeground || restartOwner.current !== renderedForeground
      || voice.controller.getSnapshot().phase !== 'IDLE') return;
    const flight = {};
    await settle(() => editor.save(async () => {
      setSendFlight(flight); preparedFlight.current = flight; setRoleSuggestion(null); setResumeIssue(null); setStreamingText('');
      const abort = new AbortController(); streamAbort.current?.abort(); streamAbort.current = abort;
      const currentResume = () => isCurrent() && restartOwner.current === renderedForeground && !abort.signal.aborted;
      return settle(async () => {
        const sent = await aiNeedV2Izvor.resumePrepared(id, command.id, { signal: abort.signal,
          onText: delta => { if (currentResume() && request.current === command) setStreamingText(value => value + delta); } });
        if (!currentResume()) return { ok: false, kod: 'AI_INTAKE_CHANGED', poruka: 'Ponovo otvorite razgovor.' };
        if (!sent.ok) setStreamingText('');
        // Even a lost/declined resume is reconciled by the same journal IDs.
        // No new key, text reconstruction, confirmation or automatic retry.
        const checked = await read(sent.ok ? sent.podatak : undefined);
        if (!currentResume()) return { ok: false, kod: 'AI_INTAKE_CHANGED', poruka: 'Ponovo otvorite razgovor.' };
        setStreamingText('');
        if (checked.ok && !sent.ok && request.current === command && checked.podatak.turn?.state !== 'SUCCEEDED')
          setResumeIssue({ conversationId: id, clientRequestId: command.id, message: sent.poruka });
        return checked.ok ? checked : sent.ok ? checked : sent;
      }, () => { if (streamAbort.current === abort) streamAbort.current = null;
        if (preparedFlight.current === flight) preparedFlight.current = null; });
    }), () => { if (sendFlight.current === flight) setSendFlight(null); });
  };
  const cancelPendingTurn = () => {
    const command = request.current;
    if (!canAct() || !razgovorId || !command || !editor.data?.recovery?.canCancel) return;
    void editor.save(async () => {
      const result = await aiNeedV2Izvor.cancelTurn(razgovorId, command.id);
      if (!isCurrent()) return { ok: false, kod: 'AI_INTAKE_CHANGED', poruka: 'Ponovo otvorite razgovor.' };
      if (!result.ok) return result;
      // Completion may win this race. Only exact canonical readback retires
      // the intent; transport abort or a lost cancel ACK cannot retire it.
      return read();
    });
  };
  const keepTranscript = (text: string) => {
    if (!canAct() || !canSubmit || request.current) return false;
    const next = [draftText.current.trimEnd(), text.trim()].filter(Boolean).join('\n');
    if (!next || next.length > 4000) return false;
    draftRevision.current += 1; draftText.current = next; setUnos(next); return true;
  };
  const voice = useHoldToTalk({
    conversationId: () => writable && !navigating.current ? conversation.current ?? '' : null,
    prepareConversation: async ({ signal, isCurrent: speechCurrent }) => {
      if (!canAct() || !canSubmit || request.current || signal.aborted || !speechCurrent()) return null;
      if (conversation.current) return null; // Existing conversations bypass preparation.
      // Reuse the first-send key. Preparation has no AI turn, draft journal or provider call.
      const opened = await aiNeedV2Izvor.openConversation(openRequestId);
      if (!isCurrent() || navigating.current || signal.aborted || !speechCurrent() || !opened.ok) return null;
      return { conversationId: opened.podatak.conversationId, adopt: () => {
        if (!isCurrent() || navigating.current || signal.aborted || !speechCurrent()) return false;
        conversation.current = opened.podatak.conversationId;
        return true;
      } };
    },
    onTranscript: input => {
      if (!input.isCurrent()) return false;
      // Held microphone: what was said is the message, sent the moment the finger lifts (owner,
      // 2026-09-23). The typed draft stays where it is. The accessible start/stop mode keeps the
      // old hand-off — the text lands in the draft for review — because a person who cannot hold
      // the button cannot pull up to cancel either, so the review IS their cancel.
      if (input.session?.mode !== 'accessible') {
        const spoken = input.text.trim();
        if (!spoken || spoken.length > 4000 || !canAct() || !canSubmit || request.current) return false;
        const bound = speechPrompt.current;
        if (bound && bound.generation === input.session.generation && (bound.blocked || (bound.lease && !bound.lease.isCurrent()))) return false;
        const lease = bound && bound.generation === input.session.generation ? bound.lease : null;
        speechPrompt.current = null; // Ownership transfers to the journalled normal-turn path before speech becomes IDLE.
        void submitTurn(spoken, null, lease);
        return true;
      }
      return keepTranscript(input.text);
    } });

  const speechScope = useRef({ dialogueEnabled, canStart: () => canAct() && !!canSubmit && !request.current });
  useSyncRef(speechScope, { dialogueEnabled, canStart: () => canAct() && !!canSubmit && !request.current });
  useEffect(() => {
    const changed = () => {
      const snapshot = voice.controller.getSnapshot();
      if (snapshot.phase === 'PERMISSION_PENDING' && snapshot.session && !speechPrompt.current) {
        const prompt = speechScope.current.dialogueEnabled ? locationPrompt.current : null;
        const lease = prompt && speechScope.current.canStart() ? prompt.acquire() : null;
        speechPrompt.current = { generation: snapshot.session.generation, lease, blocked: !!prompt && !lease };
      } else if (snapshot.phase === 'IDLE') {
        speechPrompt.current?.lease?.cancel(); speechPrompt.current = null;
      }
    };
    const unsubscribe = voice.controller.subscribe(changed);
    return () => { unsubscribe(); speechPrompt.current?.lease?.cancel(); speechPrompt.current = null; };
  }, [voice.controller]);
  const voiceBusy = voice.state.phase !== 'IDLE';
  const photosBlocked = () => !canAct() || !writable || !!request.current || voiceBusy;
  const photosBlockedShown = !actable || !writable || !!pending || voiceBusy;
  /**
   * A source chosen in the conversation's photo sheet. With a conversation it picks at once. Before the first word there is
   * none, and choosing a source is the explicit gesture that opens it (owner, 2026-10-07: "+" works before the first word
   * too), exactly as the first word or the held microphone does: the screen's one opening key, no AI turn and no draft
   * journal. The picker opens once the opened conversation and its (empty) photos are read back.
   */
  const choosePhotoSource = (source: PhotoSource) => {
    if (photosBlocked() || photoSourceAfterOpen) return;
    if (razgovorId) { void photos.pick(source); return; }
    if (!canSubmit) return;
    setPhotoSourceAfterOpen(source);
    void editor.save(async () => {
      if (!conversation.current) {
        const opened = await aiNeedV2Izvor.openConversation(openRequestId);
        if (!isCurrent()) return { ok: false, kod: 'AI_INTAKE_CHANGED', poruka: 'Ponovo otvorite razgovor.' };
        if (!opened.ok) return opened;
        conversation.current = opened.podatak.conversationId;
      }
      return read();
    }).finally(() => { if (!conversation.current) setPhotoSourceAfterOpen(null); });
  };
  useEffect(() => {
    if (!photoSourceAfterOpen || !razgovorId) return;
    if (photos.readError) { setPhotoSourceAfterOpen(null); return; }
    if (!photos.loaded || photos.busy) return;
    const source = photoSourceAfterOpen; setPhotoSourceAfterOpen(null);
    if (!photosBlocked()) void photos.pick(source);
  }, [photoSourceAfterOpen, razgovorId, photos.loaded, photos.busy, photos.readError]);
  const posalji = async () => {
    if (voice.controller.getSnapshot().phase !== 'IDLE') return;
    const prompt = dialogueEnabled && !request.current ? locationPrompt.current : null;
    const lease = prompt?.acquire() ?? null;
    if (prompt && !lease) return;
    await submitTurn(request.current?.body ?? unos.trim(), { value: unos, revision: draftRevision.current }, lease);
  };
  const noviZadatak = () => {
    if (!canAct() || request.current || (stanje?.status !== 'COMPLETED' && stanje?.status !== 'ABANDONED')) return;
    // Replace drops the old resume parameter. Keying the retained tab starts a
    // fresh owned opener; it does not delete or reopen the terminal conversation.
    navigate(() => router.replace({ pathname: '/nova', params: { entryKey: noviUuidZahtevId() } }));
  };
  // Starting over is a visible action. Never erase a journal or leave a still-unconfirmed write behind.
  const restartBlocked = () => !canAct() || !restartOwner.current || !!request.current || voice.controller.getSnapshot().phase !== 'IDLE'
    || (!!razgovorId && !photos.loaded) || photos.busy || !!photos.working || photos.unconfirmed || !!photoSourceAfterOpen || !!locationFlight.current;
  const restartBlockedShown = !actable || !renderedForeground || !!pending || voiceBusy
    || (!!razgovorId && !photos.loaded) || photos.busy || !!photos.working || photos.unconfirmed || !!photoSourceAfterOpen || locationFlying;
  const abandonAndRead = async (expectedId: string, owns: () => boolean): Promise<Ishod<IntakeSnapshot>> => {
    // A lost or rejected command receipt is not proof that the server kept the
    // conversation OPEN. Read exactly the owned conversation before deciding.
    try { await aiNeedV2Izvor.abandonConversation(expectedId); } catch { /* Readback is authoritative. */ }
    if (!owns()) return { ok: false, kod: 'AI_INTAKE_CHANGED', poruka: 'Ponovo otvorite razgovor.' };
    const confirmed = await read();
    if (!owns()) return { ok: false, kod: 'AI_INTAKE_CHANGED', poruka: 'Ponovo otvorite razgovor.' };
    if (!confirmed.ok) return confirmed;
    if (confirmed.podatak.conversation.conversationId !== expectedId
      || confirmed.podatak.conversation.status !== 'ABANDONED' || request.current)
      return { ok: false, kod: 'AI_INTAKE_ABANDON_UNCONFIRMED', poruka: 'Ne znamo da li je razgovor napušten. Proverite stanje.' };
    return confirmed;
  };
  const restart = () => {
    if (restartBlocked() || stanje?.status !== 'OPEN' || stanje.safety === 'BLOCK' || stanje.review.boundNeedId) return;
    const owner = restartOwner.current;
    const ownsRestart = () => !!owner && restartOwner.current === owner && isCurrent();
    confirmation.ask({ title: 'Početi novi razgovor?',
      message: 'Započinjete novi razgovor ispočetka. Raniji podaci se ovim ne brišu.',
      cancelLabel: 'Ostanite ovde', confirmLabel: 'Novi razgovor', onConfirm: () => {
        if (restartBlocked() || !ownsRestart()) return;
        if (!razgovorId) { navigate(() => router.replace({ pathname: '/nova', params: { entryKey: noviUuidZahtevId() } })); return; }
        return editor.save(async () => {
          setAbandoning(true);
          const confirmed = await abandonAndRead(razgovorId, ownsRestart);
          if (confirmed.ok)
            navigate(() => router.replace({ pathname: '/nova', params: { entryKey: noviUuidZahtevId() } }));
          return confirmed;
        });
      } });
  };
  const recoverCorruptLocal = () => {
    if (!isCurrent() || !accountId || !corruptLocalIntent || editor.loading || editor.busy) return;
    const ownerId = accountId, entry = focus.current;
    confirmation.ask({
      title: 'Oporaviti lokalni zapis?',
      message: 'Oštećeni zapis na ovom telefonu ne sadrži proverljiv identitet prethodnog slanja. Briše se samo taj neispravan lokalni zapis, ne poruka na serveru. Nećemo automatski ponovo slati ništa; ishod prethodnog slanja može ostati nepoznat.',
      cancelLabel: 'Odustanite', confirmLabel: 'Oporavite zapis',
      onConfirm: async () => {
        if (!entry || entry !== focus.current || !isCurrent()) return;
        const removing = await attempt(() => aiTurnIntentJournal.discardCorrupt(ownerId));
        if (removing.threw) { if (entry === focus.current && isCurrent()) await editor.refresh(); return; }
        if (entry !== focus.current || !isCurrent()) return;
        if (removing.value) setCorruptLocalIntent(false);
        await editor.refresh(); // A valid concurrent intent is reconciled, never discarded.
      },
    });
  };
  const osvezi = () => { if (!isCurrent() || navigating.current || radi || editor.loading) return;
    preparedReview.current = null;
    voice.controller.cancel('navigation'); void editor.refresh(); };
  const napusti = () => {
    if (!canAct() || !razgovorId || stanje?.status !== 'OPEN' || stanje.review.boundNeedId) return;
    const submit = () => {
      if (!canAct()) return;
      // Stop native capture before the terminal command can hide its controls.
      // Cancellation never finalizes audio or sends a transcript to the AI.
      voice.controller.cancel('navigation');
      // Returned so the confirmation waits on it (a busy confirm) instead of closing before the command is sent.
      return editor.save(async () => {
        setAbandoning(true);
        return abandonAndRead(razgovorId, isCurrent);
      });
    };
    if (abandoning.current) { void submit(); return; }
    confirmation.ask({ title: 'Napustiti razgovor?', message: 'Ovaj razgovor više ne možete da nastavite. Njegovi podaci se ovim ne brišu.',
      cancelLabel: 'Nastavite razgovor', confirmLabel: 'Napustite razgovor', tone: 'danger', onConfirm: submit });
  };

  if (!stanje) return <IntakeUnavailable loading={editor.loading} title={resumeId ? 'Razgovor o zadatku' : 'Novi zadatak'}
    error={greska ?? 'Proverite vezu i pokušajte ponovo.'} retry={invalidRoute || recoveryConversation ? undefined : osvezi} back={back}
    recover={recoveryConversation ? () => navigate(() => router.replace({ pathname: '/nova', params: { conversationId: recoveryConversation } })) : undefined}
    recoverCorrupt={corruptLocalIntent && !invalidRoute ? recoverCorruptLocal : undefined}
    overlay={confirmation.sheet} />;

  // The send is still running (the answer may be streaming): "Stiže odgovor…" is the whole truth, so no recovery is drawn.
  // Before 2026-10-07 the request was already pending here while the last read held no turn for it, and the copy below fell
  // through to "Ishod slanja nije potvrđen" with a disabled "Proverite ishod" under a reply that was arriving. Every recovery
  // branch below still applies the moment the command settles without a confirmed outcome.
  const sending = radi && sendingFlight;
  const readyToReview = taskReviewReady(editor.data?.readyReview, stanje);
  const canOpenOutcome = stanje.status === 'COMPLETED' || !!editor.data?.publicationPending;
  const preparationProblem = editor.data?.reviewPreparationProblem
    ?? (editor.data?.readyReview && !readyToReview && !canOpenOutcome ? 'Pregled više nije aktuelan. Proverite stanje pre nastavka.' : null);
  const statusCopy = sending && stanje.status === 'OPEN' ? null : stanje.status !== 'OPEN'
    ? stanje.status === 'ABANDONED' ? 'Razgovor je napušten.'
      : stanje.status === 'COMPLETED' ? 'Razgovor je završen. Sačuvani zadatak možete otvoriti iz pregleda.'
        : 'Nastavak ovog razgovora nije dostupan.'
    : abandoningShown ? 'Ne znamo da li je razgovor napušten.'
      // A dispatched attempt that can already be cancelled is one whose lease the server has let
      // go: on 2026-09-18 two of these sat at "AI još obrađuje poruku" for over two hours while the
      // function had already logged AI_PROVIDER_FAILED. The server still cannot call the turn
      // failed - it does not know what the provider did with the money - but the screen must stop
      // implying that an answer is on its way, and must name the way out.
      : preparedAvailable ? 'Prethodna poruka je sačuvana. Možete da nastavite odgovor bez ponovnog unosa.'
      : pending ? turn?.state === 'PROCESSING'
        ? editor.data?.recovery?.canCancel && editor.data.recovery.providerDispatched
          ? 'Odgovor još nije stigao.'
          : null
        : knownRetry ? null
          : editor.data?.recovery?.canCancel ? null
          : `${UNCERTAIN_ABOUT.message.title}.`
        : editor.data?.recovery?.cancelled && editor.data.recovery.providerDispatched
          ? 'Odgovor je zaustavljen. Zadatak je ostao isti.'
        : turn?.state === 'FAILED' && editor.data?.recovery?.providerDispatched
          ? 'Poruka nije obrađena. Pošaljite je ponovo.' : preparationProblem;

  return <><IntakePresentation conversationKey={`${accountId}:${accountRevision}:${resumeId ?? openRequestId}`}
    statusTitle={!sending && pending ? knownRetry ? 'Poruka nije poslata'
      : turn?.state === 'PROCESSING' && !editor.data?.recovery?.canCancel ? 'Čekamo odgovor…' : 'Proveravamo poruku' : undefined}
    correction={correction && writable ? { ...correction, onDismiss: () => { if (canAct() && !request.current) setCorrection(null); } } : undefined}
    conversationOwnerKey={`${accountId}:${accountRevision}`}
    turnRoles={turnRoles}
    conversation={stanje} value={sending && pending?.submittedDraft ? '' : unos} busy={radi}
    busyLabel={radi && !sending ? abandoningShown ? 'Proveravamo da li je razgovor napušten…' : 'Proveravamo promenu…' : undefined}
    error={conversationErrorLine(greska, { hasDraft: stanje.facts.length > 0, unconfirmedSend: unconfirmedShown, statusCopy })}
    canSubmit={!!canSubmit && !voiceBusy && !!(pending?.body ?? unos).trim()}
    canEdit={!!canSubmit && !voiceBusy && !pending} pending={!!pending} statusCopy={statusCopy}
    locationDialogueEnabled={dialogueEnabled} onLocationPromptReady={registerLocationPrompt}
    retainedLocationSpeech={retainedLocationSpeech ? { text: retainedLocationSpeech,
      canRestore: !!canSubmit && !voiceBusy && !pending
        && [unos.trimEnd(), retainedLocationSpeech.trim()].filter(Boolean).join('\n').length <= 4000,
      onRestore: () => { if (voice.controller.getSnapshot().phase === 'IDLE' && keepTranscript(retainedLocationSpeech)) setRetainedLocationSpeech(null); },
    } : undefined}
    locationDisabled={dialogueEnabled ? !writable || editor.loading || editor.uncertain
      || (!!pending && !locationFlying) || (radi && !locationFlying) || !!greska : undefined}
    sentMessage={pending?.body ?? null}
    streamingText={streamingText}
    // The "+" opens the photo sheet inside the conversation (no separate screen for adding), before the first word too.
    photosDisabled={photosBlockedShown || !!photoSourceAfterOpen}
    photos={writable ? photos : undefined} onPhotoSource={writable ? choosePhotoSource : undefined}
    // The shell draws the microphone, its notice and voice mode from this one controller; every transcript still comes
    // back through `onTranscript` above, so each guard on sending stays here.
    voice={stanje.status === 'OPEN' ? { controller: voice.controller, state: voice.state, disabled: !canSubmit || !!pending,
      onKeepText: keepTranscript } : undefined}
    roleSwitchPrompt={currentRoleSuggestion ? { onPress: openSuggestedWorker,
      disabled: !actable || !!pending || voiceBusy } : undefined}
    canReview={!currentRoleSuggestion && !!razgovorId && (readyToReview || canOpenOutcome) && editor.loaded && !radi && !editor.loading && !editor.uncertain && !pending}
    reviewReady={!currentRoleSuggestion && readyToReview}
    reviewDisabledReason={voiceBusy ? 'Završite govor pre otvaranja pregleda.' : writable ? photos.continueReason : null}
    reviewLabel={canOpenOutcome ? 'Proverite sačuvani zadatak' : stanje.review.boundNeedId ? 'Pregledajte izmene' : 'Pregledajte zadatak'}
    showReadback={!sending && !!(editor.uncertain || ((pending || abandoningShown) && stanje.status === 'OPEN') || greska || preparationProblem)}
    readbackDisabled={radi || editor.loading}
    onResumePrepared={!sending && preparedAvailable ? () => { void resumePrepared(); } : undefined}
    resumePreparedDisabled={!actable || !writable || voiceBusy || !renderedForeground}
    onCancelPending={!sending && pending && editor.data?.recovery?.canCancel ? cancelPendingTurn : undefined}
    cancelPendingDisabled={!actable}
    cancelPendingDispatched={editor.data?.recovery?.providerDispatched}
    showAbandon={!!razgovorId && stanje.status === 'OPEN' && !stanje.review.boundNeedId}
    abandonDisabled={radi || !editor.loaded || editor.loading || editor.uncertain}
    abandonLabel={abandoningShown ? 'Pokušajte ponovo da napustite razgovor' : 'Napustite razgovor'}
    onNewTask={stanje.status === 'COMPLETED' || stanje.status === 'ABANDONED' ? noviZadatak : undefined}
    newTaskDisabled={!actable || !!pending}
    onRestart={stanje.status === 'OPEN' && stanje.safety !== 'BLOCK' && !stanje.review.boundNeedId && (!!razgovorId || !!unos) ? restart : undefined}
    restartDisabled={restartBlockedShown}
    onBack={back} onSend={posalji} onRefresh={osvezi} onAbandon={napusti}
    onChange={value => { if (canAct() && writable && !request.current) {
      draftRevision.current += 1; draftText.current = value; setUnos(value);
    } }}
    onReview={() => {
      // Check the controller itself: a retained native tap may precede the
      // render that disables review. Navigation would cancel this speech.
      if (!canAct() || !razgovorId || request.current || voice.controller.getSnapshot().phase !== 'IDLE'
        || (!canOpenOutcome && !taskReviewReady(editor.data?.readyReview, stanje))
        || (writable && !photos.canContinue())) return;
      const handoff = rememberIntakeReviewReturn({ accountId: accountId!, accountRevision }, razgovorId,
        { ...(resumeId ? { conversationId: resumeId } : {}), ...(entryKey ? { entryKey } : {}) });
      if (!handoff) return;
      reviewReturn.current = handoff;
      navigate(() => router.push({ pathname: '/pregled-zadatka', params: { conversationId: razgovorId, intakeReturn: handoff.token } }));
    }} />{confirmation.sheet}</>;
}
