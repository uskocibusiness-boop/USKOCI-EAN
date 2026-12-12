import { useCallback, useEffect, useEffectEvent, useMemo, useRef, useState } from 'react';
import { ActivityIndicator, View, ScrollView, Platform, KeyboardAvoidingView, Keyboard, BackHandler, AppState, StyleSheet, type ScrollViewInstance } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { router, useFocusEffect, useLocalSearchParams } from 'expo-router';
import type { DogovorProjekcija } from '../../contracts/projections';
import type { Ishod } from '../../data/ports';
import { T } from '../../ui/Text';
import { layout } from '../../ui/system/layout';
import { sys } from '../../ui/system/tokens';
import { ActionSheet } from '../../ui/system/ActionSheet';
import { useReducedMotion } from '../../ui/system/motion';
import { PorukaHost } from '../../ui/system/Poruka';
import { V2Action } from '../../ui/v2/V2Action';
import { type AgreementTab } from '../../ui/v2/AgreementPresentation';
import { agreementWaitsForMe } from '../../ui/agreements/AgreementWorkspace';
import { AgreementCompletionReview } from '../../ui/agreements/AgreementCompletionReview';
import { AgreementProblemExits, AgreementStatusView, AgreementProblemForm, AgreementProblemNote, AgreementProblemUnknown, overviewContent } from '../../ui/agreements/AgreementOverviewParts';
import { agreementMenuActions, agreementMenuHasActions, type AgreementMenuCommands, type AgreementMenuInput } from '../../ui/agreements/agreementMenu';
import { useSyncRef } from '../../hooks/useSyncRef';
import { settle } from '../../lib/settle';
import type { OwnRating } from '../../ui/agreements/agreementStepsModel';
import { ProductHeader } from '../../ui/product/ProductDetails';
import { useIzvor } from '../../store/uloga';
import { useAgreementHistory } from '../../hooks/useAgreementHistory';
import { useOwnedEditor } from '../../hooks/useOwnedEditor';
import { useAgreementOutbox } from '../../hooks/useAgreementOutbox';
import { useAgreementPhotos } from '../../hooks/useAgreementPhotos';
import { useAgreementIncomingRefresh } from '../../hooks/useAgreementIncomingRefresh';
import type { AgreementReadingPosition } from '../../ui/AgreementChat';
import { agreementMessageHistoryService } from '../../data/agreementMessageHistoryService';
import { useSesija, sesijaSada } from '../../store/sesija';
import { AgreementThreadPresentation } from '../../ui/v2/AgreementThreadPresentation';
import { useGroupContext } from '../../ui/groups/useGroupContext';
import { ConversationChannels, privateConversationChoices } from '../../ui/groups/ConversationChannels';
import { agreementProblemService, knownProblemRefusal, type AgreementProblemSnapshot } from '../../data/agreementClientService';
import { reviewCommentsClientService } from '../../data/reviewCommentsClientService';
import { completionDenial } from '../../data/agreementCompletion';
import { calendarInstant } from '../../lib/calendarTime';
import { agreementProblemDraftScope, clearAgreementProblemDraft, readAgreementProblemDraft, rememberAgreementProblemDraft } from '../../ui/agreements/agreementProblemDraft';

/**
 * My rating of a finished Dogovor, from the review read the rating screen itself uses. `DUE` and `UNKNOWN` both keep
 * "Ocenite saradnju" on offer (a read that did not answer must not hide the only way to rate); `GIVEN` and `CLOSED` are
 * the review read saying there is nothing left to rate, and the footer says the state in words (the type lives with the step bar).
 */
type ProblemWorkspace = DogovorProjekcija & {
  problemReport: AgreementProblemSnapshot['report'];
  problemReportState: AgreementProblemSnapshot['state'] | 'UNAVAILABLE';
  ownRating: OwnRating;
};
type CompletionReview = { agreement: ProblemWorkspace; focus: object; readEpoch: number };
async function bounded<T>(operation: () => Promise<T>, ms = 15_000): Promise<T> {
  let timer: ReturnType<typeof setTimeout> | undefined;
  try {
    // Caller timeout does not claim that the server cancelled or rejected a write.
    return await Promise.race([operation(), new Promise<never>((_, reject) => {
      timer = setTimeout(() => reject(new Error('AGREEMENT_REQUEST_UNCONFIRMED')), ms);
    })]);
  } finally { if (timer !== undefined) clearTimeout(timer); }
}
/** The workspace read of one Dogovor (module level, WI-40: the compiler does not lower value blocks inside a try). */
async function readWorkspace({ izvor, id, accountId, accountRevision, ownsAccount }: { izvor: ReturnType<typeof useIzvor>; id: string;
  accountId: string; accountRevision: number; ownsAccount: () => boolean }): Promise<Ishod<ProblemWorkspace | null>> {
  try {
    const data = await bounded(() => izvor.dogovor(id));
    if (!ownsAccount()) return { ok: false, kod: 'ACCOUNT_CHANGED', poruka: 'Nalog je promenjen. Ponovo otvorite Dogovor.' };
    if (data && data.id !== id) return { ok: false, kod: 'INVALID_RESPONSE', poruka: 'Dogovor nije dostupan.' };
    if (!data) return { ok: true, podatak: null };
    // "Ocenite saradnju" stayed on the footer after the rating was saved (phone, 2026-09-23): the workspace read does
    // not say whether MY review exists. The existing own-review read does; it is asked only for a finished Dogovor
    // I am a party of, inside this same guarded read, and like the problem details below it can never erase the
    // Agreement it describes: a read that fails leaves the rating on offer.
    let ownRating: OwnRating = 'NOT_APPLICABLE';
    if (data.stanje === 'COMPLETED' && data.ucesnici.some(party => party.viSte && party.id === accountId)) {
      // It runs after the workspace read, before the Dogovor first shows; a failed read changes nothing (the rating
      // stays on offer), so it gets 5 s rather than the 15 s a command gets.
      const review = await bounded(() => reviewCommentsClientService.context(id, { accountId, accountRevision }), 5_000).catch(() => null);
      if (!ownsAccount()) return { ok: false, kod: 'ACCOUNT_CHANGED', poruka: 'Nalog je promenjen. Ponovo otvorite Dogovor.' };
      ownRating = !review?.ok ? 'UNKNOWN' : review.podatak.review ? 'GIVEN' : review.podatak.eligible ? 'DUE' : 'CLOSED';
    }
    if (data.problemOtvoren) {
      const result = await agreementProblemService.read(id, data.verzija, data.ucesnici.map(party => party.id), { accountId, accountRevision })
        .catch(() => null);
      if (!ownsAccount()) return { ok: false, kod: 'ACCOUNT_CHANGED', poruka: 'Nalog je promenjen. Ponovo otvorite Dogovor.' };
      if (result?.ok && result.podatak.state === 'AVAILABLE') {
        return { ok: true, podatak: { ...data, problemReport: result.podatak.report, problemReportState: 'AVAILABLE', ownRating } };
      }
      // Optional report details cannot erase an independently read Agreement.
      // The base open flag remains authoritative; absent/conflicting detail is unknown.
      return { ok: true, podatak: { ...data, problemReport: null,
        problemReportState: result?.ok && result.podatak.state === 'LEGACY_UNAVAILABLE' ? 'LEGACY_UNAVAILABLE' : 'UNAVAILABLE', ownRating } };
    }
    return { ok: true, podatak: { ...data, problemReport: null, problemReportState: 'ABSENT', ownRating } };
  } catch { return { ok: false, kod: 'AGREEMENT_READ_FAILED', poruka: 'Dogovor nije učitan. Proverite vezu i pokušajte ponovo.' }; }
}
function backToAgreements() { if (router.canGoBack()) router.back(); else router.replace('/dogovori'); }
function AgreementMenuSheet({ input, commands, onClose }: { input: AgreementMenuInput; commands: AgreementMenuCommands; onClose: () => void }) {
  return <ActionSheet label="Radnje Dogovora" actions={agreementMenuActions(input, commands)} onClose={onClose} />;
}
function AgreementStatus(props: { loading?: boolean; error?: boolean; retry?: () => void }) { return <AgreementStatusView {...props} back={backToAgreements} />; }
export default function Dogovor() {
  // A notification about a message opens the conversation itself, not the overview it lives behind.
  const { id, tab, messageId, from, action, pregled } = useLocalSearchParams<{ id: string | string[]; tab?: string | string[]; messageId?: string | string[]; from?: string | string[]; action?: string | string[]; pregled?: string | string[] }>();
  const session = useSesija(), accountId = session.user?.id;
  if (typeof id !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id) || !accountId) return <AgreementStatus />;
  if (messageId !== undefined && (typeof messageId !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(messageId))) return <AgreementStatus />;
  return <DogovorContent key={`${accountId}:${session.accountRevision}:${id}`} id={id} accountId={accountId} accountRevision={session.accountRevision}
    fromInbox={from === 'poruke'} requestedTab={tab === 'poruke' ? 'poruke' : 'pregled'} requestedMessageId={tab === 'poruke' ? messageId?.toLowerCase() : undefined}
    requestedCompletion={action === 'complete' && tab !== 'poruke'} requestedProblem={action === 'problem' && tab !== 'poruke'} keepPage={pregled === '1'} />;
}
function DogovorContent({ id, accountId, accountRevision, requestedTab, requestedMessageId, fromInbox, requestedCompletion = false, requestedProblem = false, keepPage = false }: {
  id: string; accountId: string; accountRevision: number; requestedTab: AgreementTab; requestedMessageId?: string; fromInbox: boolean;
  /** `pregled=1`: this page itself, not the task screen (the task screen's own fallback when it cannot find the Dogovor). */
  keepPage?: boolean;
  /** Opened from a person's "···" on the task screen: only the problem form, on its own clean page. */
  requestedProblem?: boolean;
  /** Opened from a person's card on the task screen: the completion review opens once the server allows it. */
  requestedCompletion?: boolean;
}) {
  const izvor = useIzvor();
  const [tab, updateTab] = useState<AgreementTab>(requestedTab);
  // Owner's Dogovor concept (21.11.2026): a conversation opened from a person on the task screen stands on its own, with no
  // Pregled | Poruke switch; back returns to the task screen. The terms and every step live on the task screen.
  const standaloneChat = requestedTab === 'poruke';
  const leaveChat = useCallback(() => { if (router.canGoBack()) router.back(); else router.replace('/dogovori'); }, []);
  // A retained geometry callback from a prior Poruke visit cannot acknowledge a later visit.
  // The visit is drawn from state (WI-40): the ref answers retained handlers, the state the render that made them.
  const [renderedChatVisit, setChatVisitShown] = useState<object>(() => ({}));
  const chatVisit = useRef<object>(renderedChatVisit), tabRef = useRef(tab);
  useSyncRef(chatVisit, renderedChatVisit);
  useSyncRef(tabRef, tab);
  const renewChatVisit = useCallback(() => { const visit = {}; chatVisit.current = visit; setChatVisitShown(visit); }, []);
  const setTab = useCallback((next: AgreementTab) => {
    if (next !== tabRef.current) { renewChatVisit(); tabRef.current = next; }
    updateTab(next);
  }, [renewChatVisit]);
  // The router may retain this account/Agreement while changing its tab intent.
  // Consume that change once; later renders/focus must preserve the user's tab.
  const [seenIntent, setSeenIntent] = useState({ requestedTab, requestedMessageId });
  if (seenIntent.requestedTab !== requestedTab || seenIntent.requestedMessageId !== requestedMessageId) {
    setSeenIntent({ requestedTab, requestedMessageId });
    if (tab !== requestedTab) { updateTab(requestedTab); setChatVisitShown({}); }
  }
  // Survives the foreground freshness gate and the Pregled/Poruke switch, but not
  // a different account incarnation or Agreement (the route content is keyed above).
  // An arriving P4 target creates a fresh bounded B3 window/geometry owner. It does
  // not remount the Agreement, workspace, photo intents or persistent send journal.
  // The router ID is only an intent: B3 must independently authorize the exact row.
  const chatReadingPosition = useMemo<{ current: AgreementReadingPosition }>(() => ({ current: requestedMessageId
    ? { following: false, offset: 0, anchor: { messageId: requestedMessageId, within: 0 } }
    : { following: true, offset: 0 } }), [requestedMessageId]);
  // The unsent problem description survives leaving and returning to this Dogovor (process RAM only).
  const problemDraftScope = agreementProblemDraftScope(accountId, accountRevision, id);
  const [problemOpen, setProblemOpen] = useState(() => requestedProblem || readAgreementProblemDraft(problemDraftScope) !== ''),
    [problemText, setProblemText] = useState(() => readAgreementProblemDraft(problemDraftScope));
  const [problemAttempt, setProblemAttempt] = useState<string | null>(null);
  const problemAttemptRef = useRef<string | null>(null);
  const [completionReview, setCompletionReview] = useState<CompletionReview | null>(null);
  const [completing, setCompleting] = useState(false);
  // The "···" menu of the conversation (the overview has none: its actions are rows of the page, J15), and where the page's own sections
  // stand so a menu entry can take the person to them.
  const [menuOpen, setMenuOpen] = useState(false);
  const scroller = useRef<ScrollViewInstance>(null);
  const anchors = useRef<{ problem: number | null; place: number | null }>({ problem: null, place: null });
  // A menu entry chosen in the conversation names a section of the overview: it waits here until the overview has been laid out.
  const waitingAnchor = useRef<'problem' | 'place' | null>(null);
  const reducedMotion = useReducedMotion();
  const completionDisplay = useRef<object | null>(null);
  const completionReviewRef = useRef<CompletionReview | null>(null), completionReadEpoch = useRef(0);
  // The read a review may belong to, as drawn: written together with `completionReadEpoch` (WI-40).
  const [renderedCompletionRead, setCompletionRead] = useState(0);
  const closeCompletionReview = useCallback(() => {
    completionReviewRef.current = null; setCompletionReview(null);
  }, []);
  const formFocus = useRef<object | null>(null);
  const [renderedFormFocus, setRenderedFormFocus] = useState<object | null>(null);
  useFocusEffect(useCallback(() => {
    const focus = {}; formFocus.current = focus;
    // Focus must reach effects and callbacks even before either independent read settles.
    setRenderedFormFocus(focus);
    return () => { if (formFocus.current === focus) {
      formFocus.current = null; closeCompletionReview();
      completionDisplay.current = null; setCompleting(false);
    } };
  }, [accountId, accountRevision, closeCompletionReview]));
  const ownsAccount = useCallback(() => sesijaSada().user?.id === accountId && sesijaSada().accountRevision === accountRevision, [accountId, accountRevision]);
  const read = useCallback(async (): Promise<Ishod<ProblemWorkspace | null>> => {
    // A review belongs to one exact read. Invalidate synchronously, before a refresh
    // can yield: neither a retained confirm nor a retained opener may reuse its terms.
    completionReadEpoch.current++; setCompletionRead(completionReadEpoch.current); closeCompletionReview();
    if (!ownsAccount()) return { ok: false, kod: 'ACCOUNT_CHANGED', poruka: 'Nalog je promenjen. Ponovo otvorite Dogovor.' };
    return readWorkspace({ izvor, id, accountId, accountRevision, ownsAccount });
  }, [izvor, id, accountId, accountRevision, ownsAccount, closeCompletionReview]);
  const workspace = useOwnedEditor(read);
  const [initiallyActive] = useState(() => !AppState.currentState || AppState.currentState === 'active');
  const activeRef = useRef(initiallyActive);
  const freshRef = useRef(initiallyActive), resumeGeneration = useRef(0);
  const [foreground, setForeground] = useState(initiallyActive);
  const [resumeRequired, setResumeRequired] = useState(!initiallyActive);
  const [resumeEpoch, setResumeEpoch] = useState(0);
  useEffect(() => {
    const subscription = AppState.addEventListener('change', state => {
      // Android may repeat active without leaving the foreground (for example around microphone access).
      // It is not a new visit: keep chat controls and the current workspace until a real lifecycle edge.
      if (state === 'active' && activeRef.current) return;
      closeCompletionReview();
      renewChatVisit();
      activeRef.current = state === 'active';
      freshRef.current = false;
      resumeGeneration.current++;
      setResumeEpoch(resumeGeneration.current);
      setForeground(activeRef.current); setResumeRequired(true);
    });
    return () => { subscription.remove(); activeRef.current = false; freshRef.current = false; resumeGeneration.current++; };
  }, [closeCompletionReview, renewChatVisit]);
  useEffect(() => {
    // Wait for an in-flight mutation, then replace the pre-background snapshot.
    // A retained callback remains fenced throughout the resume read.
    if (!foreground || !resumeRequired || workspace.busy) return;
    let current = true;
    const generation = resumeGeneration.current;
    void workspace.refresh().then(() => {
      if (!current || !activeRef.current || generation !== resumeGeneration.current) return;
      freshRef.current = true; setResumeRequired(false);
    });
    return () => { current = false; };
  }, [foreground, resumeRequired, resumeEpoch, workspace.busy, workspace.refresh]);
  const messages = useAgreementHistory(accountId, accountRevision, id, chatReadingPosition);
  const dogovor = workspace.data;
  // The adapter can only say "Ja" or "Sagovornik"; the workspace knows who the other person is, and a bubble
  // carries that name the way the header above it already does.
  const namedMessages = useMemo(() => (messages.data ?? []).map(message => {
    if (message.moja || !message.posiljalacAccountId) return message;
    const who = dogovor?.ucesnici.find(person => person.id === message.posiljalacAccountId)?.ime;
    return who ? { ...message, posiljalacIme: who } : message;
  }), [messages.data, dogovor?.ucesnici]);
  const enabled = foreground && !resumeRequired && !workspace.loading && !workspace.error && !workspace.busy && !workspace.uncertain;
  const writable = enabled && dogovor?.chatDostupan === true;
  // Frozen accepted people do not establish today's group membership. Read the
  // authorized group even for a legacy or initially one-person agreement.
  // A retained, authorized roster belongs to this Agreement visit, not to each
  // workspace read. The 20 s refresh temporarily fences actions through `enabled`
  // but must not discard the roster and issue another context RPC on settlement.
  const groupModel = useGroupContext(id, foreground && !resumeRequired && !workspace.error && !workspace.uncertain && !!dogovor
    && dogovor.ucesnici.some(party => party.viSte && party.id === accountId));
  const incomingChatAvailable = useRef(false);
  useSyncRef(incomingChatAvailable, dogovor?.chatDostupan === true);
  const workspaceRefresh = workspace.refresh, historyRefresh = messages.refresh;
  const refreshIncoming = useCallback(async () => {
    // Independent owned reads: permissions/terms stay fresh even while Poruke is
    // open. History never sends a message or acknowledges its display.
    await Promise.all([workspaceRefresh(),
      ...(tabRef.current === 'poruke' && incomingChatAvailable.current ? [historyRefresh('silent')] : [])]);
  }, [historyRefresh, workspaceRefresh]);
  // A join itself schedules a fresh read. Tying this owner to `enabled` would
  // close its channel on loading, rejoin after the read, then repeat forever.
  // Transient write/read fences still disable actions; they do not own a channel.
  useAgreementIncomingRefresh({ accountId, accountRevision, agreementId: id, source: izvor,
    enabled: !!dogovor && dogovor.stanje !== 'CANCELLED'
      && dogovor.ucesnici.some(party => party.viSte && party.id === accountId),
    refresh: refreshIncoming });
  const { model: outbox, state: outboxState } = useAgreementOutbox(accountId, id, writable);
  const photos = useAgreementPhotos(accountId, id, dogovor?.verzija ?? null, writable, outbox, outboxState);
  const osvezi = workspace.refresh;
  useEffect(() => {
    if (messages.data && !messages.error) void outbox.reconcile(messages.data
      .filter(message => !!message.clientMessageId && !!message.posiljalacAccountId)
      .map(message => ({ clientMessageId: message.clientMessageId!, senderAccountId: message.posiljalacAccountId!, messageId: message.id, body: message.telo,
        ...(message.fotografije?.length ? { photos: { agreementVersion: message.dogovorVerzija!, assetIds: message.fotografije.map(photo => photo.assetId) } } : {}) })));
  }, [messages.data, messages.error, outbox, outboxState.phase]);
  const deniedAttempt = outboxState.entries.filter(entry => entry.error === 'READ_ONLY' || entry.error === 'NOT_AVAILABLE')
    .map(entry => `${entry.command.clientMessageId}:${entry.attempt}`).join('|');
  useEffect(() => { if (deniedAttempt) void osvezi(); }, [deniedAttempt, osvezi]);
  // A page/window read never implies display. Only the current measured incoming rows
  // may reach B3a, with exact history/workspace/visit identity checked again at dispatch.
  const messageReadReady = tab === 'poruke' && !!dogovor && !workspace.loading && !workspace.error && !workspace.uncertain
    && dogovor.ucesnici.some(party => party.viSte && party.id === accountId)
    && foreground && !resumeRequired && !messages.loading && !messages.error && !!messages.data?.length;
  const chatAdmitted = !!dogovor && !workspace.loading && !workspace.error && !workspace.uncertain && foreground && !resumeRequired;
  const currentChat = useRef({ rows: messages.data, dogovor, ready: messageReadReady, admitted: chatAdmitted });
  useSyncRef(currentChat, { rows: messages.data, dogovor, ready: messageReadReady, admitted: chatAdmitted });
  const displayedAcks = useRef<{ focus: object | null; visit: object; rows: typeof messages.data; ids: Set<string> }>(
    { focus: null, visit: renderedChatVisit, rows: null, ids: new Set() });
  const chatCurrent = () => tabRef.current === 'poruke' && chatVisit.current === renderedChatVisit
    && renderedFormFocus !== null && formFocus.current === renderedFormFocus && ownsAccount()
    && activeRef.current && freshRef.current && currentChat.current.dogovor === dogovor
    && currentChat.current.admitted
    && !workspace.loading && !workspace.error && !workspace.uncertain && !!dogovor
    && dogovor.ucesnici.some(party => party.viSte && party.id === accountId)
    && AppState.currentState !== 'background' && AppState.currentState !== 'inactive';
  const onDisplayedMessageIds = (ids: readonly string[]) => {
    const rows = messages.data;
    if (!chatCurrent() || !messageReadReady || !currentChat.current.ready || currentChat.current.rows !== rows || !rows) return;
    let acknowledged = displayedAcks.current;
    if (acknowledged.focus !== renderedFormFocus || acknowledged.visit !== renderedChatVisit || acknowledged.rows !== rows) {
      acknowledged = { focus: renderedFormFocus, visit: renderedChatVisit, rows, ids: new Set() };
      displayedAcks.current = acknowledged;
    }
    const displayed = [...new Set(ids)].filter(messageId => !acknowledged.ids.has(messageId) && rows.some(message => message.id === messageId
      && !message.moja && !!message.posiljalacAccountId && message.posiljalacAccountId !== accountId
      && dogovor!.ucesnici.some(party => party.id === message.posiljalacAccountId)));
    // Bound each write exactly as the server contract requires. No loaded-page sweep.
    void (async () => {
      for (let index = 0; index < displayed.length; index += 50) {
        if (!chatCurrent() || !currentChat.current.ready || currentChat.current.rows !== rows || displayedAcks.current !== acknowledged) return;
        const batch = displayed.slice(index, index + 50).filter(messageId => !acknowledged.ids.has(messageId));
        if (!batch.length) continue;
        batch.forEach(messageId => acknowledged.ids.add(messageId));
        const result = await agreementMessageHistoryService.markDisplayed(id, batch, { accountId, accountRevision }).catch(() => null);
        if (!result?.ok) batch.forEach(messageId => acknowledged.ids.delete(messageId));
      }
    })();
  };
  const refreshMessages = async () => { if (chatCurrent()) await messages.refresh(); };
  const loadOlderMessages = async () => { if (chatCurrent() && currentChat.current.rows === messages.data) await messages.loadOlder(); };
  const loadNewerMessages = async () => { if (chatCurrent() && currentChat.current.rows === messages.data) await messages.loadNewer(); };
  const showLatestMessages = async () => { if (chatCurrent() && currentChat.current.rows === messages.data) await messages.showLatest(); };
  const chatVisible = tab === 'poruke' && !!dogovor && foreground && !resumeRequired;
  useFocusEffect(useCallback(() => {
    if (Platform.OS !== 'android' || !chatVisible) return;
    let current = true;
    const focus = formFocus.current;
    const subscription = BackHandler.addEventListener('hardwareBackPress', () => {
      if (!current || !focus || formFocus.current !== focus || !ownsAccount() || !activeRef.current || !freshRef.current) return false;
      // Android normally lets the IME consume Back first. If it reaches JS while
      // the keyboard is still visible, keep that same keyboard-only first step.
      if (Keyboard.isVisible()) { Keyboard.dismiss(); return true; }
      // Poruke is an inner view of this route, not another navigator entry.
      // Returning to its overview must retain pending/unknown command owners.
      if (fromInbox || standaloneChat) { if (router.canGoBack()) router.back(); else router.replace(fromInbox ? '/poruke' : '/dogovori'); }
      else setTab('pregled');
      return true;
    });
    return () => { current = false; subscription.remove(); };
  }, [chatVisible, ownsAccount, fromInbox, standaloneChat]));
  // Back from the background the overview keeps its last content, read-only, with a quiet "Osvežavamo…" line, instead of a full
  // skeleton (plan 2.6). Nothing private stays on it until the fresh read lands (the contact section waits, the place is gone),
  // every command is fenced as before, and in the background itself nothing is drawn. The conversation, with its composer and
  // its outbox, waits for the fresh read in a skeleton as it always did.
  const keepsContent = foreground && resumeRequired && !!dogovor && tab === 'pregled';
  // Opened from the task screen's "Potvrdite završetak" / "Zadatak je gotov": the same review opens once, when the
  // server's actions allow it; every permission and readback rule of this screen still applies.
  const completionAsked = useRef(requestedCompletion);
  // Opened from a person's card on the task screen (owner's Dogovor concept, 21.11.2026): only the completion review shows, over a
  // plain page, and the person is back on the task screen once it is sent or closed. No permission or an error falls back to the page.
  const [completionFlow, setCompletionFlow] = useState(requestedCompletion);
  const completionFlowRef = useRef(requestedCompletion);
  // Owner's Dogovor concept (21.11.2026): a Dogovor lives on the screen of its task (people, steps, group, changes). Opened from
  // anywhere else (a notification, Home, the schedule, ratings), the overview hands over to that screen once it knows the task.
  const handedOver = useRef(false);
  if (!requestedCompletion && !requestedProblem && tab === 'pregled' && dogovor) {
    const needId = dogovor.izvor?.zadatakId, me = dogovor.ucesnici.find(party => party.viSte && party.id === accountId);
    if (!needId || !me) { updateTab('poruke'); setChatVisitShown({}); }
  }
  useEffect(() => {
    if (handedOver.current || requestedCompletion || requestedProblem || tab !== 'pregled' || !dogovor) return;
    const needId = dogovor.izvor?.zadatakId, me = dogovor.ucesnici.find(party => party.viSte && party.id === accountId);
    // Without its task (an old Dogovor) the conversation is what is left to open.
    if (!needId || !me) return;
    handedOver.current = true;
    router.replace({ pathname: '/dogovor/zadatak', params: { needId, role: me.uloga === 'uskocer' ? 'uskocer' : 'narucilac', title: dogovor.naslov, id } });
  }, [dogovor, requestedCompletion, requestedProblem, tab, accountId, id, setTab]);
  // The server signals only new messages live, not the other side moving the Dogovor on (accepting a change, reporting or
  // confirming the end). While this screen is in front on a Dogovor that is still running, it reads again quietly every 20 s,
  // never while the completion review is open or a command is running (owner walk-through, 25.11.2026).
  const runningDogovor = !!dogovor && (dogovor.stanje === 'CONFIRMED' || dogovor.stanje === 'AWAITING_REQUESTER');
  const workspaceBusy = workspace.busy, refreshWorkspace = workspace.refresh;
  useEffect(() => {
    if (!runningDogovor || !foreground || resumeRequired || renderedFormFocus === null || completionReview !== null || completing) return;
    const timer = setInterval(() => { if (!workspaceBusy) void refreshWorkspace(); }, 20_000);
    return () => clearInterval(timer);
  }, [runningDogovor, foreground, resumeRequired, renderedFormFocus, completionReview, completing, workspaceBusy, refreshWorkspace]);
  // Party identity comes from the Agreement, not the user's currently selected intent.
  const me = dogovor?.ucesnici.find(party => party.viSte && party.id === accountId);
  const worker = me?.uloga === 'uskocer', requester = me?.uloga === 'narucilac';
  const active = dogovor?.stanje === 'CONFIRMED' || dogovor?.stanje === 'AWAITING_REQUESTER';
  // PKG-007: the server's actionState (already excluding a pending change) is the only
  // completion authority; status and party stay a necessary display condition, never a
  // substitute. Missing or unconfirmed permissions fail closed until an explicit readback.
  const radnje = dogovor?.radnje ?? null;
  const canComplete = active && !!me && !!radnje && (worker ? radnje.mozeOznacitiZavrsetak : requester && radnje.mozePotvrditiZavrsetak);
  const other = dogovor?.ucesnici.find(party => !party.viSte);
  const formCurrent = () => enabled && !!me && ownsAccount() && activeRef.current && freshRef.current &&
    renderedFormFocus !== null && formFocus.current === renderedFormFocus;
  // What the page draws (WI-40): the same condition without the live refs, which belong to handlers and effects.
  const formShown = enabled && !!me && ownsAccount() && renderedFormFocus !== null;
  // This is presentation staging only. The existing completion command still
  // owns every permission, serialization, timeout and readback rule.
  const openCompletionReview = () => {
    if (!dogovor || !canComplete || !formCurrent() || completionReviewRef.current ||
      completionReadEpoch.current !== renderedCompletionRead) return;
    const review = { agreement: dogovor, focus: renderedFormFocus!, readEpoch: renderedCompletionRead };
    completionReviewRef.current = review; setCompletionReview(review);
  };
  // The two completion steps run after each commit that draws the page, with that commit's values (WI-40: they were refs
  // rewritten on every render, so a render that drew only the status screen ran a closure of an earlier page).
  const pageDrawn = foreground && !(resumeRequired && !keepsContent) && !!dogovor;
  useEffect(() => {
    if (!pageDrawn || !completionAsked.current || !canComplete || !formCurrent()) return;
    completionAsked.current = false;
    openCompletionReview();
  });
  const leaveCompletionFlow = useEffectEvent(() => { completionFlowRef.current = false; setCompletionFlow(false); });
  const workspaceLoading = workspace.loading;
  useEffect(() => {
    // The server does not allow this step (any more): the page itself says why and what is left.
    if (pageDrawn && completionFlowRef.current && !workspaceLoading && !completing && !canComplete) leaveCompletionFlow();
  }, [pageDrawn, workspaceLoading, completing, canComplete]);
  if (!foreground || (resumeRequired && !keepsContent)) return <AgreementStatus loading />;
  if (!dogovor) return <AgreementStatus loading={workspace.loading} error={!!workspace.error} retry={() => void osvezi()} />;

  const report = dogovor.problemReport;
  const reportProblem = async () => {
    if (!formCurrent() || !active || dogovor.problemOtvoren || !(problemAttempt ?? problemText.trim())) return;
    await workspace.save(async () => {
      // Keep the original description after an unknown outcome. Only explicit
      // readback may reopen writes; a retry cannot silently replace this intent.
      const narrative = problemAttempt ?? problemText.trim();
      problemAttemptRef.current = narrative;
      setProblemAttempt(narrative);
      // WI-21: the report carries the terms version on screen; a newer one on the server is refused, not overwritten.
      const receipt = await agreementProblemService.submit(id, narrative, dogovor.verzija, { accountId, accountRevision });
      if (!receipt.ok) return knownProblemRefusal(receipt.kod) ? receipt
        : { ok: false, kod: 'PROBLEM_REPORT_UNCONFIRMED', poruka: 'Ne znamo da li je problem prijavljen. Osvežite Dogovor pa pokušajte ponovo.' };
      const next = await read();
      if (!next.ok) return next;
      const stored = next.podatak?.problemReport;
      if (!stored || stored.openedBy !== receipt.podatak.problemOpenedBy || calendarInstant(stored.openedAt) !== calendarInstant(receipt.podatak.problemOpenedAt)) {
        return { ok: false, kod: 'PROBLEM_REPORT_UNCONFIRMED', poruka: 'Ne znamo da li je problem prijavljen. Osvežite Dogovor.' };
      }
      clearAgreementProblemDraft(problemDraftScope);
      return next;
    });
  };
  /** Takes the person to a section of this page (the menu's way to the problem form and to the place). */
  const scrollToAnchor = (name: 'problem' | 'place') => {
    // Chosen from the conversation (its bar has the "···"): the section lives in the overview, so go there first and
    // scroll when that section reports its place.
    if (tabRef.current !== 'pregled') { waitingAnchor.current = name; setTab('pregled'); return; }
    const y = anchors.current[name];
    if (y !== null) scroller.current?.scrollTo({ y: Math.max(0, y - sys.space.sm), animated: !reducedMotion });
  };
  /** `shownVersion`: the terms version on the review the person confirmed (WI-21). */
  const complete = async (shownVersion: number): Promise<boolean> => {
    if (!canComplete || !enabled || !me || !ownsAccount() || !activeRef.current || !freshRef.current) return false;
    const display = {};
    let succeeded = false;
    await settle(() => workspace.save(async () => {
      // Display ownership only: the existing editor still decides whether this write can start.
      completionDisplay.current = display; setCompleting(true);
      const result = await bounded<Ishod<unknown>>(() => worker ? izvor.oznaciZavrsetak(id, shownVersion) : izvor.potvrdiZavrsetak(id, shownVersion));
      // A known server denial keeps its own copy; anything else is an unconfirmed outcome.
      if (!result.ok) return { ok: false as const, kod: result.kod, poruka: completionDenial(result.kod) ?? 'Ne znamo da li je promena sačuvana. Osvežite Dogovor pa pokušajte ponovo.' };
      const next = await read();
      if (!next.ok) return next;
      // Only the server's own terminal readback confirms; an unchanged state stays unconfirmed.
      const state = next.podatak?.stanje;
      const confirmed = worker ? state === 'AWAITING_REQUESTER' || state === 'COMPLETED' : state === 'COMPLETED';
      // Said as what did not get written, never as the normal wait for the other side ("čeka potvrdu"; review r3b).
      if (!confirmed) return { ok: false as const, kod: 'COMPLETION_NOT_CONFIRMED', poruka: worker
        ? 'Nismo uspeli da zabeležimo da je zadatak gotov. Osvežite Dogovor pa pokušajte ponovo.' : 'Nismo uspeli da zabeležimo potvrdu završetka. Osvežite Dogovor pa pokušajte ponovo.' };
      succeeded = true;
      return next;
    }), () => {
      if (completionDisplay.current === display) { completionDisplay.current = null; setCompleting(false); }
    });
    return succeeded;
  };
  // Drawn from state only (WI-40): the review, its focus and its read are written together with their refs, and a blur or a new
  // read closes the review in the same step, so the handlers below still check the live refs before they act.
  const reviewingCompletion = completionReview !== null &&
    completionReview.agreement === dogovor && completionReview.focus === renderedFormFocus &&
    completionReview.readEpoch === renderedCompletionRead && canComplete && formShown;
  const confirmCompletionReview = () => {
    if (!reviewingCompletion || completionReviewRef.current !== completionReview || !formCurrent() ||
      completionReview!.readEpoch !== completionReadEpoch.current || completionReview!.focus !== formFocus.current) return;
    // Consume before the async command starts, so two taps cannot reuse this review.
    const shownVersion = completionReview!.agreement.verzija;
    closeCompletionReview();
    void complete(shownVersion).then(ok => {
      if (!completionFlowRef.current) return;
      // Sent and read back: back to the task screen, which reads every card again. Anything else stays here with its error.
      if (ok) backToAgreements(); else { completionFlowRef.current = false; setCompletionFlow(false); }
    });
  };
  const dismissCompletionReview = () => {
    if (completionReviewRef.current === completionReview) closeCompletionReview();
    if (completionFlowRef.current && !completing) backToAgreements();
  };

  // ---- presentation (state above is untouched by PKG-011) ----
  const pendingChange = active && me && radnje?.izmenaNaCekanju ? radnje.predlogIzmene : null;
  const changeWaits = active && me && !!radnje?.izmenaNaCekanju;
  // The one place the state is said (round-1 critique A13); the words live beside the step card.
  const stepChange = { waits: !!changeWaits, mine: pendingChange ? pendingChange.moj : null };
  // What can be changed or cancelled: the rows "Izmenite uslove" and "Otkažite Dogovor" of the overview, and the same entries of the conversation's menu.
  const canChange = active && !!me && !(requester && dogovor.stanje === 'AWAITING_REQUESTER');
  const toChanges = (start: 'propose' | 'cancel') => { if (formCurrent()) router.push({ pathname: '/dogovor/[id]/izmene', params: { id, start } }); };
  /** The form takes the place of the row that opens it, at the end of the page, and the page goes there once it has a place. */
  const openProblemForm = () => {
    if (!formCurrent()) return;
    if (problemOpen) { scrollToAnchor('problem'); return; }
    waitingAnchor.current = 'problem'; setProblemOpen(true); setTab('pregled');
  };
  /** "Dogovorite se u Porukama": the conversation of this same screen. */
  const openMessages = () => { if (formCurrent()) setTab('poruke'); };
  /** "Prijavite nedolazak" (R04): support opens with this Dogovor and the matching topic selected. */
  const reportNoShow = () => {
    if (formCurrent()) router.push({ pathname: '/podrska/novi', params: { contextKind: 'AGREEMENT', contextId: id.toLowerCase(), contextRevision: String(dogovor.verzija), topic: 'NO_SHOW' } });
  };
  const openTask = me && dogovor.izvor?.zadatakId ? () => {
    const needId = dogovor.izvor?.zadatakId;
    if (!needId || !formCurrent()) return;
    router.push(requester ? { pathname: '/potrebe/[id]/pregled', params: { id: needId } } : { pathname: '/prilike/[id]', params: { id: needId } });
  } : undefined;
  // The Dogovor's "···" menu, reachable from both Pregled and Poruke.
  const menuInput: AgreementMenuInput = { party: !!me, hasOther: !!other, active, requester, canChange,
    // A conversation on its own has no overview to scroll to: the place is on the task screen.
    hasLocation: !standaloneChat && dogovor.rezim !== 'DALJINSKI' && dogovor.kontakt.lokacijaPostoji,
    problemFree: !dogovor.problemOtvoren && !report, enabled };
  // The commands reach the sheet as props, and the sheet builds its rows (WI-40: they are handlers, never called while drawing).
  const menuCommands: AgreementMenuCommands = {
    onOpenTask: openTask,
    onChange: () => toChanges('propose'), onCancel: () => toChanges('cancel'),
    onLocation: () => scrollToAnchor('place'),
    onProblem: standaloneChat ? () => { if (formCurrent()) router.push({ pathname: '/dogovor/[id]', params: { id, action: 'problem' } }); } : openProblemForm,
    onSafety: () => { if (other && formCurrent()) router.navigate({ pathname: '/bezbednost', params: { targetAccountId: other.id, agreementId: id } }); },
  };
  const hasMenu = agreementMenuHasActions(menuInput, !!me && !!dogovor.izvor?.zadatakId);
  // The same step, said at the head of Poruke only when it is mine (review r4 rd): words, never an action.
  const waitingForMe = me ? agreementWaitsForMe({ state: dogovor.stanje, requester, change: stepChange, ownRating: dogovor.ownRating }) : null;
  // ---- a problem: the note about one that was reported (and the three ways on, R04), or the form that reports one ----
  const problemNote = report
    ? <AgreementProblemNote mine={report.openedBy === accountId} openedAt={report.openedAt} narrative={report.narrative} active={active}
      keptFirst={!!problemAttempt && problemAttempt !== report.narrative} />
    : dogovor.problemOtvoren
      ? <AgreementProblemUnknown legacy={dogovor.problemReportState === 'LEGACY_UNAVAILABLE'} disabled={!enabled}
        onRefresh={dogovor.problemReportState === 'UNAVAILABLE' ? () => void osvezi() : undefined} />
      : null;
  const problemExits = problemNote && active && me
    ? <AgreementProblemExits disabled={!enabled} onMessages={openMessages} onCancel={canChange ? () => toChanges('cancel') : undefined} onNoShow={reportNoShow} />
    : null;
  const problemForm = !problemNote && active && me && problemOpen
    ? <AgreementProblemForm value={problemText} editable={enabled && !problemAttempt} kept={!!problemAttempt} busy={workspace.busy} disabled={!enabled}
      onChange={value => { if (formCurrent() && !problemAttemptRef.current) { setProblemText(value); rememberAgreementProblemDraft(problemDraftScope, value); } }}
      canSend={enabled && !!(problemAttempt ?? problemText.trim())} onSend={() => { void reportProblem(); }}
      onCancel={() => { if (formCurrent() && !problemAttemptRef.current) setProblemOpen(false); }} />
    : null;

  const openPrivateConversation = (targetId: string) => {
    if (!formCurrent() || !groupModel.current() || !groupModel.context
      || !privateConversationChoices(groupModel.context).some(choice => choice.id === targetId)) return;
    if (targetId === id) setTab('poruke');
    else router.push({ pathname: '/dogovor/[id]', params: { id: targetId, tab: 'poruke' } });
  };
  const channels = groupModel.context?.group ? <ConversationChannels context={groupModel.context} selected="private"
    error={groupModel.error}
    disabled={!enabled || groupModel.loadingMore} onPrivate={openPrivateConversation} onMore={() => { if (enabled) void groupModel.more(); }}
    onGroup={() => { if (formCurrent() && groupModel.current()) router.push({ pathname: '/dogovor/[id]/grupa', params: { id } }); }} /> : null;

  // The problem form on its own (owner's Dogovor concept): the same form, draft, command and readback, with the note and its
  // three ways on once the problem is on record; back returns to the task screen.
  if (requestedProblem && tab === 'pregled') return <SafeAreaView edges={['top', 'bottom']} style={[s.screen, s.flowPage]}>
    <ProductHeader back={backToAgreements} title="Prijavite problem" />
    <ScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={overviewContent}>
      <View style={s.stack}>
        {problemNote ?? (active && me && problemOpen ? problemForm : active && me
          ? <V2Action label="Nazad na zadatak" kind="secondary" tone="neutral" onPress={backToAgreements} />
          : <T variant="copy" tone="muted">Za ovaj Dogovor problem više ne može da se prijavi.</T>)}
        {problemExits}
        {workspace.error ? <T variant="note" tone="danger" accessibilityRole="alert">{workspace.error}</T> : null}
      </View>
    </ScrollView>
    <PorukaHost clearance={0} />
  </SafeAreaView>;
  if (completionFlow) return <SafeAreaView edges={['top', 'bottom']} style={[s.screen, s.flowPage]}>
    {reviewingCompletion ? <AgreementCompletionReview agreement={completionReview!.agreement} worker={worker}
      confirm={confirmCompletionReview} back={dismissCompletionReview} /> : null}
    <View style={s.flowWait}><ActivityIndicator color={sys.color.green} />
      <T variant="note" tone="muted">{completing ? 'Čuvamo završetak…' : 'Pripremamo pregled završetka…'}</T></View>
  </SafeAreaView>;
  return <SafeAreaView edges={['top', 'bottom']} style={s.screen}>
    {reviewingCompletion ? <AgreementCompletionReview agreement={completionReview!.agreement} worker={worker}
      confirm={confirmCompletionReview} back={dismissCompletionReview} /> : null}
    {/* Keyboard screenY and this full-screen parent share the same origin. */}
    <KeyboardAvoidingView style={s.screen} enabled={tab === 'poruke' || problemOpen} behavior={Platform.OS === 'ios' ? 'padding' : 'height'}>
      {tab === 'poruke' ? <AgreementThreadPresentation key={requestedMessageId ?? 'history'} agreement={dogovor} person={other}
        channels={channels} standalone={standaloneChat}
        waiting={waitingForMe} onOverview={standaloneChat ? leaveChat : () => setTab('pregled')}
        // The conversation's own "···" (the overview has none, J15), so "Prijavite ili blokirajte osobu" and the rest are reachable while Poruke is shown.
        onMore={hasMenu ? () => { if (ownsAccount()) setMenuOpen(true); } : undefined}
        onBack={standaloneChat && !fromInbox ? leaveChat : fromInbox ? () => {
          if (renderedFormFocus !== null && formFocus.current === renderedFormFocus && ownsAccount() && activeRef.current && freshRef.current) {
            if (router.canGoBack()) router.back(); else router.replace('/poruke');
          }
        } : () => setTab('pregled')}
        chat={{ messages: namedMessages, loading: messages.loading,
          error: messages.error, refreshing: messages.refreshing, refreshError: messages.refreshError,
          writable, terminal: !dogovor.chatDostupan, refresh: refreshMessages, refreshWorkspace: workspace.refresh, readingPosition: chatReadingPosition,
          hasOlder: !!messages.olderCursor, hasNewer: !!messages.newerCursor,
          loadingOlder: messages.loadingOlder, loadingNewer: messages.loadingNewer,
          historyError: !!messages.historyErrorDirection, historyErrorDirection: messages.historyErrorDirection,
          onLoadOlder: loadOlderMessages, onLoadNewer: loadNewerMessages, onShowLatest: showLatestMessages, onDisplayedMessageIds,
          outbox, state: outboxState, photos,
          voiceScope: { accountId, accountRevision, agreementId: id, version: dogovor.verzija, isCurrent: chatCurrent },
          support: { canAct: formCurrent, navigate: action => { if (formCurrent()) { formFocus.current = null; action(); } } } }} /> : <View style={s.flowWait}>
        {/* The old per-person overview is gone (owner, 25.11.2026): the Dogovor lives on its task's screen, and this page hands over to it. */}
        <ActivityIndicator color={sys.color.green} /><T variant="note" tone="muted">Otvaramo zadatak…</T>
      </View>}
    </KeyboardAvoidingView>
    {/* This screen covers the navigator that hosts the outcome bar, so it carries its own host, above its footer. Only the
        overview: the conversation has a composer in that place. */}
    {menuOpen && hasMenu ? <AgreementMenuSheet input={menuInput} commands={menuCommands} onClose={() => setMenuOpen(false)} /> : null}
  </SafeAreaView>;
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: sys.color.ground },
  flowPage: { backgroundColor: sys.color.surface },
  flowWait: { flex: 1, alignItems: 'center', justifyContent: 'center', gap: sys.space.sm },
  ink: { color: sys.color.ink },
  headerActions: { flexDirection: 'row', alignItems: 'center', gap: sys.space.xs },
  // The tab strip stands on the same edge as the bar above it and the page below it (`layout.gutter`), so the arrow does not move between Pregled and Poruke.
  tabs: { paddingHorizontal: layout.gutter, paddingBottom: sys.space.md },
  // What a step is about, inside the step: a proposal's lines, or the way to read the permissions again.
  stack: { gap: sys.space.sm, marginTop: sys.space.xs }, change: { gap: sys.space.xs },
});
