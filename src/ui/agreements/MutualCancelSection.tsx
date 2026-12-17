import { useCallback, useEffect, useRef, useState } from 'react';
import { StyleSheet, TextInput, View } from 'react-native';
import { mutualCancelService, MUTUAL_CANCEL_REFUSALS, type MutualCancelProposal, type MutualCancelState } from '../../data/mutualCancelClientService';
import type { ReceiptAccount } from '../../data/serverReceipt';
import { useSyncRef } from '../../hooks/useSyncRef';
import { noviUuidZahtevId } from '../../lib/idempotencija';
import { DOGOVORENA_ZONA } from '../../lib/dogovorenoVreme';
import { civilClock, civilDay, zonedParts } from '../calendar/calendarPresentation';
import { T } from '../Text';
import { brandAction, field, inset, sys } from '../system/tokens';
import { V2Action } from '../v2/V2Action';

/**
 * O-35 (owner, 06.12.2026): ending a Dogovor by agreement. One side proposes (a note is optional), the other accepts or declines
 * within 48 hours; accepted, the Dogovor is cancelled and it does not count against anyone's reliability. A one-sided cancellation
 * stays where it was, with its reason. Every rule is the server's; this section says the state and carries the person's choice.
 */
export const MUTUAL_NOTE_LIMIT = 500;
const UNKNOWN = 'Ne znamo da li je radnja uspela. Proverite trenutno stanje pre novog pokušaja.';

/** "petak 12. dec. u 14:30", in Serbian time, the zone both parties read a Dogovor in. */
export function mutualDeadline(iso: string): string {
  const parts = zonedParts(new Date(iso), DOGOVORENA_ZONA);
  return `${civilDay(parts.date)} u ${civilClock(parts.time)}`;
}

/** The one sentence that says where a proposal stands, from the reader's side. */
export function mutualStatusLine(p: MutualCancelProposal, counterpart: string | null): string | null {
  const other = counterpart || 'Druga strana';
  switch (p.status) {
    case 'PENDING': return p.proposedByMe ? `Čeka se odgovor do ${mutualDeadline(p.expiresAt)}.` : `Odgovorite do ${mutualDeadline(p.expiresAt)}.`;
    case 'ACCEPTED': return 'Dogovor je sporazumno prekinut. To ne utiče na pouzdanost.';
    case 'DECLINED': return p.proposedByMe ? `${other}: sporazumni prekid nije prihvaćen. Dogovor ostaje na snazi.` : 'Odbili ste sporazumni prekid. Dogovor ostaje na snazi.';
    case 'WITHDRAWN': return p.proposedByMe ? 'Povukli ste predlog za sporazumni prekid.' : 'Predlog za sporazumni prekid je povučen.';
    case 'EXPIRED': return 'Predlog za sporazumni prekid je istekao bez odgovora.';
    case 'SUPERSEDED': return null;
  }
}

type Props = {
  agreementId: string; account: ReceiptAccount; termsVersion: number | null; counterpartName: string | null;
  /** Re-read the Dogovor: an accepted proposal has cancelled it. */
  onEnded: () => void;
  /** Whether the section offers anything right now, so the screen can tell its own "Otkažite Dogovor" apart. */
  onState?: (state: MutualCancelState | null) => void;
  current: () => boolean; disabled?: boolean;
  /** The two ways to end a Dogovor stand together: the one-sided cancellation is the section's last line. */
  onCancelAlone?: () => void;
};

export function MutualCancelSection({ agreementId, account, termsVersion, counterpartName, onEnded, onState, current, disabled = false, onCancelAlone }: Props) {
  const [state, setState] = useState<MutualCancelState | null>(null), [loaded, setLoaded] = useState(false);
  const [error, setError] = useState<string | null>(null), [busy, setBusy] = useState(false);
  const [composing, setComposing] = useState(false), [note, setNote] = useState(''), [confirming, setConfirming] = useState<string | null>(null);
  // One key per composed proposal: a retry after an unknown outcome is the same proposal, never a second one.
  const key = useRef<{requestId:string; agreementId:string; termsVersion:number; note:string; accountId:string; accountRevision:number} | null>(null);
  const inFlight = useRef(false);
  const onStateRef = useRef(onState); useSyncRef(onStateRef, onState);
  const onEndedRef = useRef(onEnded); useSyncRef(onEndedRef, onEnded);
  const readGeneration = useRef(0);
  const mounted = useRef(false);
  const acceptedNotified = useRef<string | null>(null);
  const read = useCallback((notifyEnd = false) => {
    const generation = ++readGeneration.current;
    return mutualCancelService.read(agreementId, account).then(result => {
      if (!mounted.current || generation !== readGeneration.current || !current()) return;
      // Only the current service response may replace the proposal and retire its confirmation.
      setConfirming(null);
      setLoaded(true);
      if (!result.ok) { setState(null); onStateRef.current?.(null); setError(result.poruka); return; }
      setState(result.podatak); onStateRef.current?.(result.podatak);
      const latest = result.podatak?.latest;
      if (notifyEnd && termsVersion !== null && latest?.status === 'ACCEPTED' && acceptedNotified.current !== latest.proposalId) {
        acceptedNotified.current = latest.proposalId;
        setError(null); onEndedRef.current();
      }
    });
  }, [agreementId, account, current, termsVersion]);
  useEffect(() => {
    mounted.current = true; void read(true);
    const readGenerationNow = readGeneration;
    return () => { mounted.current = false; readGenerationNow.current++; };
  }, [read]);

  const write = async (work: () => ReturnType<typeof mutualCancelService.respond>, after?: (p: MutualCancelProposal) => void) => {
    if (inFlight.current || busy || disabled || !mounted.current || !current()) return;
    inFlight.current = true; setBusy(true); setError(null);
    try {
      const result = await work();
      if (!mounted.current || !current()) return;
      if (result.ok) { after?.(result.podatak); }
      else setError(MUTUAL_CANCEL_REFUSALS.has(result.kod) || result.kod === 'MUTUAL_CANCEL_OUTCOME_CHANGED' ? result.poruka : UNKNOWN);
      await read(true);
    } finally { inFlight.current = false; if (mounted.current && current()) setBusy(false); }
  };
  const retryRead = async () => {
    if (inFlight.current || busy || disabled || !mounted.current || !current()) return;
    inFlight.current = true; setBusy(true); setError(null);
    try { await read(true); }
    finally { inFlight.current = false; if (mounted.current && current()) setBusy(false); }
  };
  const propose = () => {
    if (termsVersion === null || inFlight.current || busy || disabled || !current()) return;
    const command = {agreementId, termsVersion, note:note.trim(), accountId:account.accountId, accountRevision:account.accountRevision};
    const previous = key.current;
    if (previous && (previous.agreementId !== command.agreementId || previous.termsVersion !== command.termsVersion
      || previous.note !== command.note || previous.accountId !== command.accountId || previous.accountRevision !== command.accountRevision)) {
      setError('Prethodni zahtev još nije razjašnjen. Proverite stanje; za izmenu odustanite od ovog predloga pa otvorite novi.');
      void read(); return;
    }
    key.current ??= {...command, requestId:noviUuidZahtevId()};
    const clientRequestId = key.current.requestId;
    void write(() => mutualCancelService.propose({ agreementId, termsVersion, note:command.note, clientRequestId }, account),
      () => { key.current = null; setComposing(false); setNote(''); });
  };
  const answer = (p: MutualCancelProposal, accept: boolean) => void write(() => mutualCancelService.respond(p, accept, account),
    () => { setConfirming(null); });
  const withdraw = (p: MutualCancelProposal) => void write(() => mutualCancelService.withdraw(p, account));

  if (!loaded) return <T variant="meta" tone="muted">Proveravamo da li postoji predlog za sporazumni prekid…</T>;
  // Not the reader's Dogovor any more, or nothing the server could say: only the one-sided way stays.
  const latest = state?.latest ?? null, open = latest?.status === 'PENDING' ? latest : null;
  const line = latest && !open ? mutualStatusLine(latest, counterpartName) : null;
  const who = counterpartName || 'Druga strana';
  return <View style={s.section} accessibilityLiveRegion="polite">
    <T variant="heading" accessibilityRole="header">Završetak saradnje</T>
    {error ? <>
      <T variant="copy" tone="danger" accessibilityRole="alert">{error}</T>
      <V2Action tone="neutral" kind="quiet" label="Osvežite stanje" disabled={busy || disabled} onPress={() => void retryRead()} />
    </> : null}
    {open && !open.proposedByMe ? <View style={s.card}>
      <T variant="bodyStrong">{`${who} predlaže sporazumni prekid`}</T>
      {open.note ? <View style={s.quote}><T variant="meta" tone="muted">Napomena</T><T variant="copy">{open.note}</T></View> : null}
      <T variant="copy" tone="muted">{`Ako prihvatite, Dogovor se prekida i to ne utiče na pouzdanost. ${mutualStatusLine(open, counterpartName)}`}</T>
      {confirming === open.proposalId
        ? <>
          <T variant="copy">Dogovor će biti prekinut i ne može se vratiti.</T>
          <V2Action tone="neutral" kind="destructive" label="Da, prekinite Dogovor" style={s.danger} loading={busy} disabled={disabled}
            onPress={() => answer(open, true)} />
          <V2Action tone="neutral" kind="quiet" label="Nazad" disabled={busy} onPress={() => setConfirming(null)} />
        </>
        : <>
          <V2Action tone="neutral" label="Prihvatite prekid" style={brandAction} disabled={busy || disabled} onPress={() => setConfirming(open.proposalId)} />
          <V2Action tone="neutral" kind="quiet" label="Odbijte" loading={busy} disabled={busy || disabled} onPress={() => answer(open, false)} />
        </>}
    </View> : null}
    {open && open.proposedByMe ? <View style={s.card}>
      <T variant="bodyStrong">Vaš predlog za sporazumni prekid čeka odgovor</T>
      {open.note ? <View style={s.quote}><T variant="meta" tone="muted">Napomena</T><T variant="copy">{open.note}</T></View> : null}
      <T variant="copy" tone="muted">{mutualStatusLine(open, counterpartName)}</T>
      <V2Action tone="neutral" kind="quiet" label="Povucite predlog" loading={busy} disabled={busy || disabled} onPress={() => withdraw(open)} />
    </View> : null}
    {line ? <T variant="copy" tone="muted">{line}</T> : null}
    {state?.canPropose && !composing ? <>
      <T variant="copy" tone="muted">Ako se obe strane slažu, Dogovor možete prekinuti sporazumno. To ne utiče na pouzdanost.</T>
      <V2Action tone="neutral" label="Predložite sporazumni prekid" style={brandAction} disabled={busy || disabled || termsVersion === null}
        onPress={() => { setComposing(true); setError(null); }} />
    </> : null}
    {state?.canPropose && composing ? <View style={s.card}>
      <T variant="bodyStrong">Predlog za sporazumni prekid</T>
      <T variant="copy" tone="muted">{`${who} ima 48 sati da odgovori. Do tada Dogovor važi.`}</T>
      <TextInput value={note} onChangeText={value => setNote(value.slice(0, MUTUAL_NOTE_LIMIT))} editable={!busy && !disabled} multiline
        placeholder="Napomena (nije obavezno)" placeholderTextColor={sys.color.muted} maxLength={MUTUAL_NOTE_LIMIT}
        accessibilityLabel="Napomena uz predlog, nije obavezna" style={[field, s.note]} />
      <V2Action tone="neutral" label="Pošaljite predlog" style={brandAction} loading={busy} disabled={disabled || termsVersion === null} onPress={propose} />
      <V2Action tone="neutral" kind="quiet" label="Odustanite" disabled={busy} onPress={() => { key.current = null; setComposing(false); setNote(''); }} />
    </View> : null}
    {onCancelAlone ? <V2Action tone="neutral" label={state?.canPropose || open ? 'Otkažite jednostrano' : 'Otkažite Dogovor'} kind="destructive"
      disabled={busy || disabled} onPress={onCancelAlone} /> : null}
  </View>;
}

const s = StyleSheet.create({
  section: { gap: sys.space.md },
  card: { ...inset, gap: sys.space.sm, backgroundColor: sys.color.surface, borderWidth: StyleSheet.hairlineWidth, borderColor: sys.color.cardLine },
  quote: { gap: 2, paddingLeft: sys.space.md, borderLeftWidth: 3, borderLeftColor: sys.color.lineStrong },
  note: { minHeight: 88, paddingTop: 12, textAlignVertical: 'top' },
  danger: { minHeight: brandAction.minHeight, borderRadius: brandAction.borderRadius, borderWidth: 1, borderColor: sys.color.danger },
});
