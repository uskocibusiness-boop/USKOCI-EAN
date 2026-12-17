/* eslint-disable @typescript-eslint/no-require-imports -- closure cleanup loads its modules only when the account closes */
import { useCallback, useEffect, useEffectEvent, useRef, useState } from 'react';
import { Platform, ScrollView, StyleSheet, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { Press } from '../Press';
import { T } from '../Text';
import { FactArt } from '../system/FactArt';
import { layout } from '../system/layout';
import { sys } from '../system/tokens';
import type { ClosureExecutionState } from '../../data/closureExecutionClientService';
import { prepareDiscoveryErasure } from '../../data/recentSearchesKey';
import type { AccountClosingStanding } from '../../data/accountClosingStanding';
import type { Ishod } from '../../data/ports';
import { vreme } from '../../lib/vreme';
import { PrimaryButton } from './AuthControls';

/** The signed-in account the check belongs to; null while signed out or on the public recovery link. */
export type AccountClosingScope = { accountId: string; accountRevision: number } | null;

export const accountClosingCopy = {
  title: 'Nalog se zatvara.',
  closedTitle: 'Nalog je zatvoren.',
  body: 'Zatvaranje ovog naloga je pokrenuto. Pristup je ograničen dok se zatvaranje proverava i završava.',
  // The two sentences below are the closure flow's own (ClosurePresentation), kept word for word.
  closedBody: 'Pristup nalogu je ugašen. Podaci za prijavu su uklonjeni i sesije su završene.',
  steps: (done: number, total: number) => `Provereni koraci: ${done} od ${total}.`,
  closedAt: (at: string) => `Završeno: ${vreme(at)}`,
  unavailable: 'Zadaci, prijave i Dogovori nisu dostupni dok traje zatvaranje.',
  check: 'Proverite stanje',
  support: 'Otvorite privatnu podršku',
  signOut: 'Odjavite se sa ovog uređaja',
  checkFailed: 'Ne možemo da proverimo stanje. Pokušajte ponovo.',
  signOutFailed: 'Odjava trenutno nije uspela. Pokušajte ponovo.',
} as const;

type Found = { key: string; execution: ClosureExecutionState | null };


type ClosingVisit = { current: { scope: NonNullable<AccountClosingScope>; key: string } | null };
/**
 * The closing read and the sign-out, outside the hook so React Compiler can compile the hook (WI-40): their
 * try/catch/finally and `throw` stay plain JavaScript. Moved verbatim; the hook passes its ref and setters.
 */
async function readClosingStanding(manual: boolean, visit: ClosingVisit, setFound: (value: Found | null) => void,
  setWorking: (value: 'check' | 'signOut' | null) => void, setMessage: (value: string | null) => void) {
    const owner = visit.current;
    if (!owner) return;
    if (manual) { setWorking('check'); setMessage(null); }
    let result: Ishod<AccountClosingStanding> | null = null;
    try {
      const { readAccountClosingStanding } = require('../../data/accountClosingStanding') as typeof import('../../data/accountClosingStanding');
      const { closureIntentJournal } = require('../closure/closureIntent') as typeof import('../closure/closureIntent');
      result = await readAccountClosingStanding(owner.scope, async () => {
        const saved = await closureIntentJournal.load(owner.scope.accountId);
        return saved?.kind === 'START' ? saved.clientRequestId : null;
      });
    } catch { result = null; }
    if (visit.current !== owner) return;
    if (manual) setWorking(null);
    if (result?.ok) {
      setFound(result.podatak.closing ? { key: owner.key, execution: result.podatak.execution } : null);
      if (result.podatak.closing && result.podatak.execution?.state === 'CLOSED'
        && result.podatak.execution.authoritative && result.podatak.execution.accountId === owner.scope.accountId) {
        // The navigator remains mounted under this overlay. The purge retires
        // all old draft writers before waiting for disk, including on CLOSED.
        try {
          const { sesijaSada } = require('../../store/sesija') as typeof import('../../store/sesija');
          if (sesijaSada().user?.id !== owner.scope.accountId || sesijaSada().accountRevision !== owner.scope.accountRevision) return;
          const { forgetGroupConversationDrafts } = require('../../data/groupConversationDraft') as typeof import('../../data/groupConversationDraft');
          const { forgetAgreementOutboxes } = require('../../data/agreementOutbox') as typeof import('../../data/agreementOutbox');
          const storage = require('../../data/appStorage').default;
          // Capture every boundary before disk or native teardown can yield to
          // a new account. Failure in one namespace must not skip the others.
          const erasures: Promise<unknown>[] = [
            forgetGroupConversationDrafts(owner.scope.accountId, storage),
            forgetAgreementOutboxes(owner.scope.accountId, storage),
            prepareDiscoveryErasure(owner.scope.accountId, storage).confirm(),
          ];
          if (Platform.OS === 'android') {
            try {
              const { prepareVoiceFileErasure } = require('../../features/voiceMessages/nativeVoiceFiles') as typeof import('../../features/voiceMessages/nativeVoiceFiles');
              erasures.push(prepareVoiceFileErasure().confirm());
            } catch (error) { erasures.push(Promise.reject(error)); }
          }
          const erased = await Promise.allSettled(erasures);
          if (erased.some(result => result.status === 'rejected')) throw new Error('LOCAL_DRAFT_ERASURE_FAILED');
        } catch {
          if (visit.current === owner) setMessage('Lokalni nacrti nisu potpuno uklonjeni. Odjavite se da uređaj ponovo pokuša da ih ukloni.');
        }
      }
    }
    else if (manual) setMessage(accountClosingCopy.checkFailed);
}
async function signOutClosing(visit: ClosingVisit, working: 'check' | 'signOut' | null,
  setWorking: (value: 'check' | 'signOut' | null) => void, setMessage: (value: string | null) => void) {
    const owner = visit.current;
    if (!owner || working) return;
    setWorking('signOut'); setMessage(null);
    try {
      const { authClientService } = require('../../data/authClientService') as typeof import('../../data/authClientService');
      await authClientService.signOutLocal(owner.scope);
    } catch {
      if (visit.current === owner) setMessage(accountClosingCopy.signOutFailed);
    } finally {
      if (visit.current === owner) setWorking(null);
    }
}

/**
 * After sign-in, and after every restore, the root asks once whether this account is closing (data/accountClosingStanding).
 * Only a confirmed ACCOUNT_CLOSING answer shows the closing state; an open account, an offline read or any other failure shows
 * nothing and blocks nothing, so an ordinary sign-in never waits for this read.
 *
 * The data modules are required when the read runs, not when the root layout loads: they pull the Supabase client, which the
 * root's own test harnesses keep out on purpose, and a failure to load them is "nothing known", like any failed read.
 */
export function useAccountClosing(scope: AccountClosingScope) {
  const key = scope ? `${scope.accountId}:${scope.accountRevision}` : null;
  const [found, setFound] = useState<Found | null>(null);
  const [workRecord, setWorkRecord] = useState<{ key: string | null; value: 'check' | 'signOut' | null } | null>(null);
  const [messageRecord, setMessageRecord] = useState<{ key: string | null; value: string | null } | null>(null);
  const working = workRecord?.key === key ? workRecord.value : null;
  const message = messageRecord?.key === key ? messageRecord.value : null;
  const setWorking = useCallback((value: 'check' | 'signOut' | null) => setWorkRecord({ key, value }), [key]);
  const setMessage = useCallback((value: string | null) => setMessageRecord({ key, value }), [key]);
  // One object per account incarnation: a read or a sign-out that outlives it changes nothing.
  const visit = useRef<{ scope: NonNullable<AccountClosingScope>; key: string } | null>(null);
  const readInFlight = useRef<{ owner: NonNullable<ClosingVisit['current']>; promise: Promise<void> } | null>(null);
  const manualInFlight = useRef<{ owner: NonNullable<ClosingVisit['current']>; promise: Promise<void> } | null>(null);

  const runManual = useCallback((owner: NonNullable<ClosingVisit['current']>, command: () => Promise<void>) => {
    if (manualInFlight.current?.owner === owner) return manualInFlight.current.promise;
    const promise = command();
    manualInFlight.current = { owner, promise };
    const clear = () => { if (manualInFlight.current?.promise === promise) manualInFlight.current = null; };
    void promise.then(clear, clear);
    return promise;
  }, []);

  const read = useCallback((manual: boolean) => {
    const owner = visit.current;
    if (!owner) return Promise.resolve();
    if (readInFlight.current?.owner === owner) return readInFlight.current.promise;
    const promise = readClosingStanding(manual, visit, setFound, setWorking, setMessage);
    readInFlight.current = { owner, promise };
    const clear = () => { if (readInFlight.current?.promise === promise) readInFlight.current = null; };
    void promise.then(clear, clear);
    return promise;
  }, [setWorking, setMessage]);

  // The scope is sampled when the account incarnation (`key`) changes, never on its own: a token refresh is not a new
  // account and asks nothing again. Read through an effect event so the effect's dependencies are complete (WI-40).
  const sampledScope = useEffectEvent(() => scope);
  useEffect(() => {
    const scope = sampledScope();
    if (!scope || !key) { visit.current = null; return; }
    const owner = { scope: { accountId: scope.accountId, accountRevision: scope.accountRevision }, key };
    visit.current = owner;
    void read(false);
    return () => { if (visit.current === owner) visit.current = null; };
  }, [key, read]);

  const check = useCallback(() => {
    const owner = visit.current;
    if (owner && !working) void runManual(owner, () => read(true));
  }, [read, runManual, working]);

  const signOut = useCallback(() => {
    const owner = visit.current;
    if (!owner) return Promise.resolve();
    return runManual(owner, () => signOutClosing(visit, working, setWorking, setMessage));
  }, [runManual, working, setWorking, setMessage]);

  const state = found && found.key === key ? found : null;
  return { closing: !!state, execution: state?.execution ?? null, working, message, check, signOut: () => { void signOut(); } };
}

/**
 * "Nalog se zatvara": what the guard has already decided, shown instead of a home screen whose every read it refuses. It
 * names the stage and, when this device started the closing, its progress; nothing about it is guessed. Private support is
 * the one place the guard still admits besides the closure itself, so it is offered while the closing runs.
 */
export function AccountClosingScreen({ execution, working, message, onCheck, onSupport, onSignOut }: {
  execution: ClosureExecutionState | null; working: 'check' | 'signOut' | null; message: string | null;
  onCheck: () => void; onSupport: () => void; onSignOut: () => void;
}) {
  const insets = useSafeAreaInsets();
  const closed = execution?.state === 'CLOSED';
  const busy = working !== null;
  const steps = !closed && execution?.totalSteps ? { done: execution.completedSteps ?? 0, total: execution.totalSteps } : null;
  return <View testID="account-closing-screen" accessibilityViewIsModal style={[s.screen, { paddingTop: insets.top }]}>
    <ScrollView contentContainerStyle={[s.scroll, { paddingBottom: Math.max(layout.zone, insets.bottom + sys.space.base) }]}>
      <View style={s.column}>
        <View style={s.well} accessible={false} importantForAccessibility="no-hide-descendants">
          {/* The closure flow's own pictures (ClosurePresentation): a clock while it runs, a quiet check once closed. */}
          <FactArt kind={closed ? 'check' : 'clock'} size={48} muted={closed} />
        </View>
        <T accessibilityRole="header" variant="title">{closed ? accountClosingCopy.closedTitle : accountClosingCopy.title}</T>
        <View accessibilityLiveRegion="polite" style={s.status}>
          <T variant="copy">{closed ? accountClosingCopy.closedBody : accountClosingCopy.body}</T>
          {steps ? <T variant="meta" tone="muted">{accountClosingCopy.steps(steps.done, steps.total)}</T> : null}
          {closed && execution?.closedAt ? <T variant="meta" tone="muted">{accountClosingCopy.closedAt(execution.closedAt)}</T> : null}
          {!closed ? <T variant="meta" tone="muted">{accountClosingCopy.unavailable}</T> : null}
        </View>
        {message ? <T accessibilityRole="alert" variant="note" tone="danger">{message}</T> : null}
        <View style={s.actions}>
          {closed ? <PrimaryButton title={accountClosingCopy.signOut} busy={working === 'signOut'} disabled={busy} onPress={onSignOut} />
            : <>
              <PrimaryButton title={accountClosingCopy.check} busy={working === 'check'} disabled={busy} onPress={onCheck} />
              <LinkAction label={accountClosingCopy.support} disabled={busy} onPress={onSupport} />
              <LinkAction label={accountClosingCopy.signOut} disabled={busy} onPress={onSignOut} />
            </>}
        </View>
      </View>
    </ScrollView>
  </View>;
}

function LinkAction({ label, disabled, onPress }: { label: string; disabled: boolean; onPress: () => void }) {
  return <Press accessibilityRole="button" accessibilityLabel={label} accessibilityState={{ disabled }} disabled={disabled} onPress={onPress} style={s.link}>
    <T variant="action" tone={disabled ? 'muted' : 'green'}>{label}</T>
  </Press>;
}

// A state of the app, told the way the others are: the 80 well with its picture, the title (21), the sentences 12 apart, and the
// actions 8 apart. The edge is the screen's own (20, it was 22) and the top is 24 under the status bar (it was 28).
const s = StyleSheet.create({
  screen: { position: 'absolute', top: 0, right: 0, bottom: 0, left: 0, backgroundColor: sys.color.surface },
  scroll: { flexGrow: 1, paddingHorizontal: layout.gutter, paddingTop: layout.section, alignItems: 'center' },
  column: { width: '100%', maxWidth: layout.maxWidth, gap: sys.space.base },
  well: { width: 80, height: 80, borderRadius: sys.radius.card, backgroundColor: sys.color.wash, alignItems: 'center', justifyContent: 'center' },
  status: { gap: sys.space.sm },
  actions: { gap: sys.space.sm, marginTop: sys.space.sm },
  link: { minHeight: layout.touch, justifyContent: 'center', alignSelf: 'flex-start' },
});
