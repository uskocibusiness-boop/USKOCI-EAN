import { APPLICATION_NOTE_CONTACT_MESSAGE, textHasContact } from '../../../../contracts/contactDetails';
import { useCallback, useMemo, useRef, useState } from 'react';
import { useFocusEffect, useLocalSearchParams, useRouter } from 'expo-router';
import type { PotrebaProjekcija, PrilikaProjekcija, RadnikProfilProjekcija } from '../../../../contracts/projections';
import type { Ishod, PodnesiPrijavuKomanda } from '../../../../data/ports';
import { applicationRefusalGuidance, boundedApplicationSelectionRead, conclusiveApplicationRefusal, isApplicationContentExpired, readApplicationSubmitResult, readApplicationCapacity, type ApplicationCapacityContext, type ApplicationContentExpired } from '../../../../data/applicationSelectionClientService';
import { applicationCommandJournal, type ApplicationCommandRecord } from '../../../../data/applicationCommandJournal';
import type { ReceiptAccount } from '../../../../data/serverReceipt';
import { applicationComposerDraftMemory, reconcileApplicationCapacityDraft, reconcileApplicationExecutionDraft } from '../../../../data/applicationComposerDraftMemory';
import { fixedApplicationPrice } from '../../../../data/needDetailPresentation';
import { useOwnedEditor } from '../../../../hooks/useOwnedEditor';
import { noviZahtevId } from '../../../../lib/idempotencija';
import { sesijaSada, useSesija } from '../../../../store/sesija';
import { useIzvor } from '../../../../store/uloga';
import { ApplicationComposerPresentation, ComposerUnavailable, type ApplicationDraft } from '../../../../ui/v2/ApplicationComposerPresentation';
import { ApplicationReceiptServiceOffer } from '../../../../ui/workerProfile/ApplicationServiceOffer';
import { rememberApplicationServiceSuggestion } from '../../../../data/aiCorrectionIntent';

/** The phone could not keep the request: a fresh read of the task cannot fix that, so no refresh is offered beside it. */
const NOT_SAVED_ON_DEVICE = 'Prijava nije sačuvana na telefonu. Oslobodite prostor na telefonu i pokušajte ponovo.';
const NOT_RETIRED_ON_DEVICE = 'Stara prijava nije uklonjena sa telefona. Pokušajte ponovo; nova prijava još nije otvorena.';
const JOURNAL_RECOVERY_REQUIRED = 'Prvo proverite da li je prethodna prijava poslata. Izaberite „Proverite da li je poslato“.';
type Receipt = { prijavaId: string; verzija: number; hash: string; osnovaCene?: 'TOTAL' | 'HOURLY' };
type Loaded = { need: PotrebaProjekcija; opportunity: PrilikaProjekcija; profile: RadnikProfilProjekcija; receipt: Receipt | null; capacity: ApplicationCapacityContext | null };
type Pending = { applicationPriceBasis: 'TOTAL' | 'HOURLY' | null; command: PodnesiPrijavuKomanda; need: PotrebaProjekcija; opportunity: PrilikaProjekcija; profile: RadnikProfilProjekcija; result: Ishod<Receipt> | null; inFlight: boolean; reconciled: boolean; offerEligible?: boolean };
const newSession = () => ({ pending: null as Pending | null, draft: null as ApplicationDraft | null, navigated: false,
  offerReceiptId: null as string | null, offerReceiptVersion: null as number | null, focused: false, focusToken: 0,
  readRevision: 0, reading: false, journaling: false, journalRecovery: false, resetting: false, notice: null as string | null });
type Session = ReturnType<typeof newSession>;
/** A refresh only reads the original command's result. An absent or incomplete
 * receipt cannot retire the journal or authorize a different request. */
type RecoveredApplication = { state: 'CONFIRMED'; applicationId: string } | { state: 'CONTENT_EXPIRED' };
async function recoverSavedApplication(record: ApplicationCommandRecord, account: ReceiptAccount, current: () => boolean,
  knownExpired?: ApplicationContentExpired): Promise<Ishod<RecoveredApplication | null>> {
  // A strict terminal reply already read for this exact command needs only
  // local journal retirement. Refreshing it must not resubmit or reread terms.
  const result = knownExpired ?? await readApplicationSubmitResult(record.command, account);
  if (!current()) return { ok: false, kod: 'STALE_READ', poruka: 'Osvežite pa pokušajte ponovo.' };
  let recovered: RecoveredApplication;
  if (result.ok) {
    if (result.podatak.state === 'NOT_FOUND') return { ok: true, podatak: null };
    const receipt = result.podatak.receipt;
    if (record.applicationPriceBasis !== undefined && record.applicationPriceBasis !== receipt.osnovaCene) {
      return { ok: false, kod: 'APPLICATION_SELECTION_INVALID_RECEIPT', poruka: 'Način obračuna cene se ne poklapa sa sačuvanom prijavom. Proverite svoje prijave.' };
    }
    recovered = { state: 'CONFIRMED', applicationId: receipt.prijavaId };
  } else {
    if (!isApplicationContentExpired(result)) return result;
    recovered = { state: 'CONTENT_EXPIRED' };
  }
  try {
    const retired = await applicationCommandJournal.clear(account.accountId, record.needId, record.command.clientRequestId, current);
    if (!current()) return { ok: false, kod: 'STALE_READ', poruka: 'Osvežite pa pokušajte ponovo.' };
    if (!retired) return { ok: false, kod: 'APPLICATION_JOURNAL_RETIRE_FAILED', poruka: NOT_RETIRED_ON_DEVICE };
  } catch { return { ok: false, kod: 'APPLICATION_JOURNAL_RETIRE_FAILED', poruka: NOT_RETIRED_ON_DEVICE }; }
  return { ok: true, podatak: recovered };
}
/** A NEW offer follows the task's own term. Older unconfirmed journals are never rewritten:
 * those exact commands bypass this draft normalizer and keep their original key/terms. */
function withTaskPrice(draft: ApplicationDraft, need: PotrebaProjekcija): ApplicationDraft {
  const canonical = { ...draft, start: null, end: null };
  if (need.rezimCene !== 'MY_PRICE') return canonical;
  const people = canonical.people;
  const price = fixedApplicationPrice(need, /^\d+$/.test(people) ? Number(people) : NaN);
  return { ...canonical, people, price: price === null ? '' : String(price) };
}
export default function Prijava() {
  const params = useLocalSearchParams<{ id?: string }>();
  const id = typeof params.id === 'string' ? params.id : undefined;
  const izvor = useIzvor();
  const { user, accountRevision } = useSesija();
  return <OwnedPrijava key={`${user?.id ?? ''}:${accountRevision}:${id ?? ''}`} id={id} izvor={izvor}
    accountId={user?.id} accountRevision={accountRevision} />;
}
function OwnedPrijava({ id, izvor, accountId, accountRevision }: {
  id: string | undefined; izvor: ReturnType<typeof useIzvor>; accountId: string | undefined; accountRevision: number;
}) {
  const router = useRouter();
  const draftScope = useMemo(() => accountId && id ? { accountId, accountRevision, needId: id } : null,
    [accountId, accountRevision, id]);
  // One uncertain intent survives a retained tab, but never an A→B→A transition.
  // PKG-006: the same intent also survives remount/cold restore through the durable
  // per-account/Need command journal; only its own server outcome retires it.
  const [session, setSession] = useState(newSession);
  const lease = useRef<Session>({ ...session });
  const publish = useCallback(() => setSession({ ...lease.current,
    pending: lease.current.pending ? { ...lease.current.pending } : null,
    draft: lease.current.draft ? { ...lease.current.draft } : null }), []);
  const [validation, setValidation] = useState<string | null>(null);
  useFocusEffect(useCallback(() => {
    lease.current.focused = true; lease.current.focusToken++; publish();
    return () => { lease.current.focused = false; lease.current.offerReceiptId = null;
      if (lease.current.pending) lease.current.pending.offerEligible = false; publish(); };
  }, [publish]));
  const read = useCallback(async (): Promise<Ishod<Loaded>> => {
    const generation = ++lease.current.readRevision, focus = lease.current.focusToken;
    lease.current.reading = true; lease.current.navigated = false;
    const ownsRead = () => lease.current.focused && lease.current.focusToken === focus && generation === lease.current.readRevision &&
      !!accountId && sesijaSada().user?.id === accountId && sesijaSada().accountRevision === accountRevision;
    if (!id || !accountId) { lease.current.reading = false; return { ok: false, kod: 'UNAVAILABLE', poruka: 'Podaci za prijavu nisu dostupni.' }; }
    try {
      lease.current.notice = null;
      const previous = lease.current.pending;
      let storedRecord: ApplicationCommandRecord | null = previous && !previous.inFlight && !previous.result?.ok &&
        !(previous.result && conclusiveApplicationRefusal(previous.result)) ? {
          version: 1, accountId, needId: id, command: previous.command,
          ...(previous.applicationPriceBasis === null ? {} : { applicationPriceBasis: previous.applicationPriceBasis }),
        } : null;
      if (!previous) {
        // Restore identity before reading the parent: a committed application can
        // outlive visibility of its task. Reading never resends the command.
        try {
          const stored = await applicationCommandJournal.load(accountId, id);
          if (!ownsRead()) return { ok: false, kod: 'STALE_READ', poruka: 'Osvežite pa pokušajte ponovo.' };
          if (stored.state === 'CORRUPT') {
            await applicationCommandJournal.discard(accountId, id);
            if (!ownsRead()) return { ok: false, kod: 'STALE_READ', poruka: 'Osvežite pa pokušajte ponovo.' };
            lease.current.notice = 'Sačuvana prijava na telefonu se nije mogla pročitati, pa je uklonjena. Proverite svoje prijave.';
          } else if (stored.state === 'PRESENT') storedRecord = stored.record;
          lease.current.journalRecovery = false;
          setValidation(value => value === JOURNAL_RECOVERY_REQUIRED ? null : value);
        } catch {
          lease.current.journalRecovery = true;
          return { ok: false, kod: 'APPLICATION_JOURNAL_READ_FAILED',
            poruka: 'Ne možemo da proverimo prethodno poslatu prijavu. Pokušajte ponovo.' };
        }
      }
      if (storedRecord) {
        const knownExpired = previous?.result && isApplicationContentExpired(previous.result) ? previous.result : undefined;
        const recovered = await recoverSavedApplication(storedRecord, { accountId, accountRevision }, ownsRead, knownExpired);
        if (!ownsRead()) return { ok: false, kod: 'STALE_READ', poruka: 'Osvežite pa pokušajte ponovo.' };
        if (!recovered.ok) return recovered;
        if (recovered.podatak) {
          // Exact owner-scoped evidence retires this request. The list shows the
          // current application and any required price review, without a new send.
          lease.current.pending = null; lease.current.draft = null; lease.current.navigated = true;
          if (draftScope) applicationComposerDraftMemory.clear(draftScope);
          if (recovered.podatak.state === 'CONTENT_EXPIRED') {
            router.replace('/moje-prijave');
            return { ok: false, kod: 'AGREEMENT_CONTENT_EXPIRED', poruka: 'Otvaramo sačuvanu evidenciju završene saradnje.' };
          }
          router.replace({ pathname: '/moje-prijave', params: { prijavaId: recovered.podatak.applicationId } });
          return { ok: false, kod: 'APPLICATION_RECEIPT_FOUND', poruka: 'Prijava je pronađena. Otvaramo Vaše prijave.' };
        }
      }
      const [liveOpportunity, liveNeed, liveProfile] = await boundedApplicationSelectionRead(Promise.all([
        izvor.prilika(id), izvor.potreba(id), izvor.mojRadnikProfil(),
      ]));
      if (!ownsRead()) return { ok: false, kod: 'STALE_READ', poruka: 'Osvežite pa pokušajte ponovo.' };
      const opportunity = liveOpportunity ?? lease.current.pending?.opportunity;
      const need = liveNeed ?? lease.current.pending?.need;
      const profile = liveProfile ?? lease.current.pending?.profile;
      if (!opportunity || !need || !profile) return { ok: false, kod: 'UNAVAILABLE', poruka: 'Podaci za prijavu nisu dostupni. Proverite zadatak i svoj profil.' };
      // An uncertain command is always recovered exactly, without a new declaration read.
      const capacityRead = !storedRecord && !lease.current.pending && profile.stanje === 'ACTIVE' && opportunity.primaNovePrijave === true
        ? await boundedApplicationSelectionRead(readApplicationCapacity(need.id,need.revizija,profile.id,{accountId,accountRevision})) : null;
      if (!ownsRead()) return { ok:false,kod:'STALE_READ',poruka:'Osvežite pa pokušajte ponovo.' };
      if (capacityRead && !capacityRead.ok) return capacityRead;
      const capacity = capacityRead?.ok ? capacityRead.podatak : null;
      if (storedRecord && !lease.current.pending) {
        const command = storedRecord.command;
        // Missing old metadata stays unknown; a current task cannot fill it in.
        lease.current.pending = { applicationPriceBasis: storedRecord.applicationPriceBasis ?? null, command, need, opportunity, profile,
          result: null, inFlight: false, reconciled: false };
        lease.current.draft = { price: String(command.cenaRsd), people: String(command.pokrivenaMesta), note: command.napomena ?? '',
          start: command.predlozeniPocetak, end: command.predlozeniKraj, providerCapacity: command.providerCapacity, executionScope:command.executionScope };
        if (draftScope) applicationComposerDraftMemory.clear(draftScope);
      }
      // Displayed terms and command revision come from the same Need read.
      const displayedOpportunity = { ...opportunity, naslov: need.naslov, podrucjeTekst: need.podrucjeTekst, vremeTekst: need.vremeTekst,
        pokrivenost: need.pokrivenost, rezimCene: need.rezimCene, osnovaCene: need.osnovaCene, ponudjenaCena: need.ponudjenaCena };
      if (!lease.current.draft) lease.current.draft = withTaskPrice((draftScope ? applicationComposerDraftMemory.read(draftScope) : null)
        ?? { price: '', people: '1', note: '', start: null, end: null }, need);
      else if (!lease.current.pending) lease.current.draft = withTaskPrice(lease.current.draft, need);
      if (!lease.current.pending && capacity && lease.current.draft) {
        lease.current.draft = reconcileApplicationCapacityDraft(lease.current.draft, capacity, need.revizija);
        lease.current.draft = reconcileApplicationExecutionDraft(lease.current.draft, capacity.executionScopes, need.revizija);
      }
      if (lease.current.pending) lease.current.pending.reconciled = !lease.current.pending.inFlight;
      const result = lease.current.pending?.result;
      return { ok: true, podatak: { opportunity: displayedOpportunity, need, profile, capacity, receipt: result?.ok ? result.podatak : null } };
    } catch { return { ok: false, kod: 'READ_FAILED', poruka: 'Podatke za prijavu trenutno nije moguće učitati. Proverite vezu i pokušajte ponovo.' }; }
    finally { if (generation === lease.current.readRevision) { lease.current.reading = false; publish(); } }
  }, [id, izvor, draftScope, accountId, accountRevision, router, publish]);
  const editor = useOwnedEditor(read), data = editor.data;
  const focusToken = session.focusToken, readRevision = session.readRevision;
  const currentAccount = () => !!accountId && sesijaSada().user?.id === accountId && sesijaSada().accountRevision === accountRevision;
  const current = () => lease.current.focused && lease.current.focusToken === focusToken && lease.current.readRevision === readRevision && currentAccount();
  const refresh = () => { if (current() && !lease.current.reading && !lease.current.pending?.inFlight && !lease.current.resetting && !lease.current.journaling) void editor.refresh(); };
  const back = () => {
    if (!current()) return;
    if (lease.current.navigated) return;
    lease.current.navigated = true;
    if (router.canGoBack()) router.back();
    else if (id) router.replace({ pathname: '/prilike/[id]', params: { id } });
    else router.replace('/zadaci');
  };
  const submit = async () => {
    if (!current() || !data || !lease.current.draft || lease.current.pending?.inFlight || lease.current.journaling || lease.current.journalRecovery || lease.current.resetting || lease.current.reading || editor.busy || editor.uncertain || !accountId) return;
    if (lease.current.pending?.result && (conclusiveApplicationRefusal(lease.current.pending.result) || isApplicationContentExpired(lease.current.pending.result))) return;
    // The price and people sent are derived from the same Need read as the revision, never from a stale draft.
    const draft = withTaskPrice(lease.current.draft, data.need);
    if (!lease.current.pending) {
      const price = /^\d+$/.test(draft.price) ? Number(draft.price) : NaN;
      const people = /^\d+$/.test(draft.people) ? Number(draft.people) : NaN;
      if (!Number.isSafeInteger(price) || price < 1 || price > 2_147_483_647 || !Number.isSafeInteger(people) ||
          people < 1 || people > data.need.pokrivenost.preostalo) { setValidation('Unesite cenu u dinarima i broj ljudi koji staje u preostala mesta.'); return; }
      if (data.profile.stanje !== 'ACTIVE' || data.opportunity.primaNovePrijave !== true) { setValidation('Proverite trenutni zadatak i aktivan radni profil.'); return; }
      // Contacts are exchanged after the Agreement; the note stays here to be edited.
      if (textHasContact(draft.note)) { setValidation(APPLICATION_NOTE_CONTACT_MESSAGE); return; }
      const providerCapacity = data.capacity?.capacity === 'UNKNOWN' ? (draft.capacityDeclarationRevision === 0 && draft.capacityCategoryId === data.capacity.categoryId && draft.capacityNeedRevision === data.need.revizija ? draft.providerCapacity : undefined) : data.capacity?.capacity;
      if (!data.capacity || (providerCapacity !== 'PRIVATE' && providerCapacity !== 'BUSINESS')) { setValidation('Izaberite u kom svojstvu pružate ovu uslugu.'); return; }
      const scopes=data.capacity.executionScopes;
      const mixed=data.need.detalji?.geografija?.acceptsRemote===true || scopes!==undefined;
      const executionScope=draft.executionNeedRevision===data.need.revizija?draft.executionScope:undefined;
      if(mixed&&(!executionScope||!scopes?.includes(executionScope))){setValidation('Proverite način izvršenja zadatka.');return;}
      const command: PodnesiPrijavuKomanda = Object.freeze({ clientRequestId: noviZahtevId('prijava'), potrebaId: data.need.id, potrebaRevizija: data.need.revizija,
        radnikProfilId: data.profile.id, pokrivenaMesta: Number(draft.people), cenaRsd: Number(draft.price),
        // New applications never invent a second term; old saved commands keep their exact original fields.
        predlozeniPocetak: null, predlozeniKraj: null, napomena: draft.note.trim() || null, providerCapacity, providerCapacityRevision: data.capacity.revision, ...(mixed?{executionScope}: {}) });
      // PKG-006: the identity is durable before any I/O. Without it nothing is sent, and the
      // composer stays editable for a plain retry (no request ever left this device).
      lease.current.journaling = true; publish();
      const applicationPriceBasis = data.need.rezimCene === 'MY_PRICE' && data.need.osnovaCene === 'HOURLY' ? 'HOURLY' : 'TOTAL';
      try { await applicationCommandJournal.save({ version: 1, accountId, needId: data.need.id, command, applicationPriceBasis }, current); }
      catch (error) {
        if (current()) {
          // Another retained composer or an unread/corrupt journal is a recovery case, not proof of a full disk.
          const needsRecovery = error instanceof Error && ['APPLICATION_COMMAND_UNRESOLVED',
            'APPLICATION_COMMAND_PAYLOAD_CHANGED', 'APPLICATION_COMMAND_JOURNAL_INVALID'].includes(error.message);
          if (needsRecovery) lease.current.journalRecovery = true;
          setValidation(needsRecovery ? JOURNAL_RECOVERY_REQUIRED : NOT_SAVED_ON_DEVICE);
        }
        return;
      }
      finally { lease.current.journaling = false; if (current()) publish(); }
      // From here the exact command, rather than editable fields, owns recovery.
      if (draftScope) applicationComposerDraftMemory.clear(draftScope);
      if (!current() || lease.current.pending) return;
      lease.current.pending = { applicationPriceBasis, need: data.need, opportunity: data.opportunity, profile: data.profile, result: null, inFlight: false, reconciled: false, command, offerEligible: true };
      publish();
    }
    void editor.save(async () => {
      setValidation(null);
      const pending = lease.current.pending!;
      pending.inFlight = true; pending.reconciled = false;
      let result: Ishod<Receipt>;
      try {
        const currentPriceBasis = data.need.rezimCene === 'MY_PRICE' && data.need.osnovaCene === 'HOURLY' ? 'HOURLY' : 'TOTAL';
        // An old journal may never have reached the server. The same revision must not
        // reinterpret its frozen total as an hourly rate on its first committed write.
        result = pending.applicationPriceBasis === null ||
          pending.command.potrebaRevizija === data.need.revizija && pending.applicationPriceBasis !== currentPriceBasis
          ? { ok: false, kod: 'APPLICATION_PRICE_BASIS_REVIEW_REQUIRED', poruka: 'Sačuvana prijava ima drugačiji način obračuna cene. Proverite svoje postojeće prijave.' }
          : await izvor.podnesiPrijavu(pending.command);
      }
      // The notice names the button under it, "Proverite da li je poslato" (r6: it said "Proverite stanje").
      catch { result = { ok: false, kod: 'APPLICATION_SELECTION_UNCONFIRMED', poruka: 'Ne znamo da li je prijava stigla. Izaberite „Proverite da li je poslato“.' }; }
      finally { pending.inFlight = false; }
      if (result.ok && result.podatak.osnovaCene !== pending.applicationPriceBasis) {
        result = { ok: false, kod: 'APPLICATION_SELECTION_INVALID_RECEIPT', poruka: 'Osnovica cene nije potvrđena. Proverite da li je prijava poslata.' };
      }
      pending.result = result;
      if (result.ok && current() && pending.offerEligible) { lease.current.offerReceiptId = result.podatak.prijavaId; lease.current.offerReceiptVersion = result.podatak.verzija; pending.offerEligible = false; }
      // Only an exact refusal in the original focus settles the route's second fence.
      // Success belongs to the editor receipt; a late success/refusal still needs fresh readback.
      pending.reconciled = current() && (conclusiveApplicationRefusal(result) || isApplicationContentExpired(result));
      // Success or an exact SQLSTATE-bound retained outcome may retire only
      // this durable identity. Expiry never supplies a fresh success receipt.
      if (result.ok) {
        await applicationCommandJournal.clear(accountId, pending.command.potrebaId, pending.command.clientRequestId).catch(() => undefined);
      } else if (isApplicationContentExpired(result) && current()) {
        const ownsTerminal = () => current() && lease.current.pending === pending && pending.result === result;
        const recovered = await recoverSavedApplication({ version: 1, accountId, needId: pending.command.potrebaId, command: pending.command },
          { accountId, accountRevision }, ownsTerminal, result);
        if (ownsTerminal()) {
          if (recovered.ok && recovered.podatak?.state === 'CONTENT_EXPIRED') {
            lease.current.pending = null; lease.current.draft = null; lease.current.navigated = true;
            if (draftScope) applicationComposerDraftMemory.clear(draftScope);
            router.replace('/moje-prijave');
          } else if (!recovered.ok) setValidation(recovered.poruka);
        }
      }
      if (lease.current.focused && currentAccount()) publish();
      return result.ok ? { ok: true, podatak: { ...data, receipt: result.podatak } } : result;
    }, { settledFailure: result => conclusiveApplicationRefusal(result) || isApplicationContentExpired(result) });
  };
  if (!data || !session.draft) return <ComposerUnavailable loading={editor.loading} message={editor.error ?? 'Podaci za prijavu nisu dostupni.'}
    retry={refresh} back={back} />;
  const pending = session.pending;
  const contentExpired = pending?.result && isApplicationContentExpired(pending.result) ? pending.result : null;
  // Only SQLSTATE-bound submit evidence may retire this exact intent. A matching message,
  // a fresh collection read or IDEMPOTENCY_KEY_REUSED never does.
  const refusal = pending?.result && conclusiveApplicationRefusal(pending.result) ? pending.result : null;
  const guidance = refusal ? applicationRefusalGuidance(refusal) : null;
  const reset = pending && refusal && !editor.uncertain ? async () => {
    const livePending = lease.current.pending;
    if (!current() || !accountId || editor.busy || !livePending || livePending.command !== pending.command || livePending.inFlight ||
      livePending.result !== refusal || lease.current.resetting || lease.current.journaling || lease.current.reading) return;
    const ownsReset = () => current() && lease.current.pending === livePending && livePending.result === refusal && !livePending.inFlight;
    // Synchronous latch also fences two retained callbacks in the same event turn.
    lease.current.resetting = true; publish();
    try {
      const retired = await applicationCommandJournal.clear(accountId, livePending.command.potrebaId, livePending.command.clientRequestId, ownsReset);
      if (!ownsReset()) return;
      if (!retired) { setValidation(NOT_RETIRED_ON_DEVICE); return; }
      lease.current.pending = null;
      lease.current.draft = withTaskPrice(lease.current.draft!, data.need);
      if (draftScope) applicationComposerDraftMemory.remember(draftScope, lease.current.draft);
      setValidation(null);
      await editor.refresh();
    } catch { if (ownsReset()) setValidation(NOT_RETIRED_ON_DEVICE); }
    finally {
      lease.current.resetting = false;
      if (lease.current.focused && currentAccount()) publish();
    }
  } : undefined;
  const priceBasisReview = pending?.applicationPriceBasis === null ||
    pending?.result?.ok === false && pending.result.kod === 'APPLICATION_PRICE_BASIS_REVIEW_REQUIRED';
  const pendingHelp = contentExpired ? {
    lines: ['Sačuvana evidencija završene saradnje dostupna je u Vašim prijavama.'],
    actions: [{ label: 'Otvorite moje prijave', onPress: refresh }],
  } : priceBasisReview ? {
    lines: ['Sačuvana prijava ostaje na telefonu dok proveravate postojeće prijave.'],
    actions: [{ label: 'Otvorite moje prijave', onPress: () => { if (current()) router.push('/moje-prijave'); } }],
  } : pending && !data.receipt && (!refusal || guidance) ? {
    lines: guidance?.messages.length ? guidance.messages : ['Vaša prijava ostaje sačuvana dok proveravate profil majstora.'],
    actions: [
      ...((!refusal || guidance?.profile) ? [{ label: 'Dopunite profil majstora', onPress: () => { if (current()) router.push('/profil/radnik'); } }] : []),
      ...(guidance?.calendar ? [{ label: 'Otvorite raspored', onPress: () => { if (current()) router.push('/raspored'); } }] : []),
    ],
  } : null;
  const currentNeed = pending?.need ?? data.need;
  const currentOpp = pending?.opportunity ?? data.opportunity;
  return <ApplicationComposerPresentation applicationPriceBasis={pending?.applicationPriceBasis} need={currentNeed} opportunity={currentOpp}
    askProviderCapacity={data.capacity?.capacity === 'UNKNOWN'}
    executionScopes={currentNeed.detalji?.geografija?.acceptsRemote===true || data.capacity?.executionScopes!==undefined
      ? data.capacity?.executionScopes ?? []
      : undefined}
    draft={session.draft} change={draft => { if (current() && !editor.busy && !lease.current.pending && !lease.current.resetting && !lease.current.journaling && !lease.current.journalRecovery && !lease.current.reading) {
      const previous = lease.current.draft;
      const explicitChoice = data.capacity?.capacity === 'UNKNOWN' && data.capacity.revision === 0 && (draft.providerCapacity === 'PRIVATE' || draft.providerCapacity === 'BUSINESS') && (draft.providerCapacity !== previous?.providerCapacity || previous?.capacityDeclarationRevision === 0);
      const normalized = data.capacity ? reconcileApplicationCapacityDraft({ ...draft, capacityDeclarationRevision: explicitChoice ? 0 : previous?.capacityDeclarationRevision }, data.capacity, data.need.revizija) : draft;
      lease.current.draft = withTaskPrice(reconcileApplicationExecutionDraft(normalized,data.capacity?.executionScopes,data.need.revizija), data.need);
      if (draftScope) applicationComposerDraftMemory.remember(draftScope, lease.current.draft);
      setValidation(null); publish();
    } }}
    busy={editor.busy || !!pending?.inFlight || session.resetting || session.journaling} pending={!!pending} uncertain={editor.uncertain || session.journalRecovery || (!!pending && !contentExpired && (!pending.reconciled || pending.applicationPriceBasis === null) && !data.receipt)} confirmed={!!data.receipt}
    // A conclusive refusal carries its outcome beside the new-offer action immediately.
    // Other failures keep their error and exact-command retry; a collection read never proves refusal.
    error={validation ?? session.notice ?? (contentExpired ? contentExpired.poruka : pending?.applicationPriceBasis === null
      ? 'Prethodna prijava nema potvrđen način obračuna. Proverite da li je poslata ili otvorite svoje prijave.'
      : refusal && !editor.uncertain
      ? `Ova prijava nije primljena. ${refusal.poruka}`
      : editor.error ?? (pending && !data.receipt && !editor.uncertain
        ? 'Ne znamo da li je prijava stigla. Pošaljite istu prijavu još jednom — ako je već stigla, neće biti poslata dvaput.'
        : null))}
    refreshHelps={!contentExpired && validation !== NOT_SAVED_ON_DEVICE && validation !== NOT_RETIRED_ON_DEVICE}
    canSubmit={!contentExpired && !session.journalRecovery && data.profile.stanje === 'ACTIVE' && data.opportunity.primaNovePrijave === true && (!!pending || !!data.capacity)}
    // The same two facts that decide canSubmit, said in words with the way out (owner's rule: a grey button has a reason beside it).
    blocked={contentExpired ? null : data.profile.stanje !== 'ACTIVE'
      ? { reason: 'Profil majstora još nije aktivan — bez njega ponuda ne može da se pošalje.', actionLabel: 'Dopunite profil majstora',
        onAction: () => { if (current()) router.push('/profil/radnik'); } }
      // A task that closed under the draft is a dead end without a way on (r6): the other tasks are it. Back stays the
      // header's arrow, so the way on is not "Nazad na zadatak" a second time.
      : data.opportunity.primaNovePrijave !== true ? { reason: 'Zadatak više ne prima prijave.', actionLabel: 'Pogledajte druge zadatke',
        onAction: () => { if (current() && !lease.current.navigated) { lease.current.navigated = true; router.replace('/zadaci'); } } } : null}
    // Owner, 30.11.2026: optional one-time offer ONLY on the fresh receipt.
    afterConfirmation={data.receipt && pending?.result?.ok && accountId && session.offerReceiptId === data.receipt.prijavaId && session.offerReceiptVersion === data.receipt.verzija ? <ApplicationReceiptServiceOffer
      key={`${accountId}:${accountRevision}:${data.receipt.prijavaId}:${data.receipt.verzija}`} receiptOnly
      input={{accountId,accountRevision,applicationId:data.receipt.prijavaId,applicationVersion:data.receipt.verzija,needId:currentNeed.id,profileId:data.profile.id}}
      onDismiss={() => { if (current()) { lease.current.offerReceiptId = null; publish(); } }}
      openProfile={() => { if (current()) router.push('/profil/razgovor'); }}
      service={currentNeed.detalji?.kategorija?.trim() || currentNeed.naslov}
      openConversation={service => { if (!current() || !accountId || !data.receipt
        || lease.current.offerReceiptId !== data.receipt.prijavaId || lease.current.offerReceiptVersion !== data.receipt.verzija) return;
        lease.current.offerReceiptId = null; publish();
        const topic = rememberApplicationServiceSuggestion({accountId,accountRevision},service,{
          taskTitle:currentNeed.naslov,
          executionScope:pending?.command.executionScope,
        });
        router.push(topic ? { pathname: '/profil/razgovor', params: { aiCorrection:topic.token } } : '/profil/razgovor'); }} /> : undefined}
    submit={submit} back={back} refresh={refresh} reset={reset} pendingHelp={pendingHelp}
    openApplications={() => { if (!current() || !data.receipt || lease.current.navigated) return; lease.current.navigated = true;
      router.replace({ pathname: '/moje-prijave', params: { prijavaId: data.receipt.prijavaId, nova: '1' } }); }} />;
}
