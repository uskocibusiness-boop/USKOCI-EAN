import { useCallback, useEffect, useRef, useState } from 'react';
import { AppState, BackHandler } from 'react-native';
import { useFocusEffect, useLocalSearchParams, useRouter } from 'expo-router';
import type { MojaPrijavaProjekcija } from '../../contracts/projections';
import type { Ishod, Izvor, PovuciPrijavuKomanda } from '../../data/ports';
import { applicationSelectionErrors, boundedApplicationSelectionRead } from '../../data/applicationSelectionClientService';
import { readApplicationCommandState, readExistingApplicationInterval, readStaleApplicationCapacity, type StaleApplicationCapacity, type ApplicationCommandState } from '../../data/myApplicationsClientService';
import { applicationSection } from '../../data/myApplicationsView';
import { ownApplicationsScope, type OwnApplicationsPageRequest } from '../../data/ownApplicationsPage';
import { ru4Production, type Ru4RazresiPrijavuInput } from '../../data/ru4Production';
import { positiveInteger, sameId } from '../../data/serverReceipt';
import { fixedApplicationPrice, readableTitle } from '../../data/needDetailPresentation';
import { useOwnApplicationsPager } from '../../hooks/useOwnApplicationsPager';
import { useAgreementIncomingRefresh } from '../../hooks/useAgreementIncomingRefresh';
import { useOwnedEditor } from '../../hooks/useOwnedEditor';
import { noviZahtevId } from '../../lib/idempotencija';
import { calendarInstant } from '../../lib/calendarTime';
import { sesijaSada, useSesija } from '../../store/sesija';
import { useIzvor } from '../../store/uloga';
import { MyApplicationsPresentation, type ApplicationsPaging, type ApplicationsTab, type OfferEdit } from '../../ui/v2/MyApplicationsPresentation';
import { useConfirmSheet } from '../../ui/system/ConfirmSheet';
import { poruka } from '../../ui/system/Poruka';

type Intent = { kind: 'withdraw'; command: PovuciPrijavuKomanda } | { kind: 'resolve'; command: Ru4RazresiPrijavuInput };
type Pending = { expectedPriceBasis: 'TOTAL' | 'HOURLY'; intent: Intent; row: MojaPrijavaProjekcija; inFlight: boolean; reconciled: boolean;
  result: 'receipt' | 'unknown' | 'rejected' | null; code: string | null };
type Loaded = { notice: string | null };
type Session = { focused: boolean; active: boolean; token: number; readRevision: number; reading: boolean;
  editRevision: number; editingLoading: boolean; tab: ApplicationsTab; hardReload: boolean;
  expanded: string | null; draft: OfferEdit | null; original: OfferEdit | null; draftFor: string | null;
  capacityReview: {forRow: string; facts: StaleApplicationCapacity; chosen?: 'PRIVATE' | 'BUSINESS'; executionScope?: 'ON_SITE'|'REMOTE'} | null;
  pending: Pending | null; message: string | null };
const newSession = (): Session => ({ focused: false, active: AppState.currentState !== 'background' && AppState.currentState !== 'inactive',
  token: 0, readRevision: 0, reading: false, editRevision: 0, editingLoading: false, tab: 'all', hardReload: false,
  expanded: null, draft: null, original: null, draftFor: null, capacityReview: null, pending: null, message: null });
const NO_ROWS: MojaPrijavaProjekcija[] = [];

/**
 * EX-04 S2 (B10): the same list a page at a time, in the server's own sets (one per tab). The screen's editor keeps owning the read, the reconciliation of a pending command and
 * the commands; the pager owns the rows, the server's counts and the next page. Until the pager has answered for the tab now asked for, the screen is loading, never showing another
 * set's applications under this one's title. `destination` is the application a notification named: the rest of the shown set is read until it is met.
 */
function usePagedApplications(source: Izvor, tab: ApplicationsTab, destination: string | null) {
  const readPage = useCallback((request: OwnApplicationsPageRequest, signal?: AbortSignal) => source.mojePrijaveStrana(request, { signal }), [source]);
  const scope = ownApplicationsScope(tab);
  const { state, pager } = useOwnApplicationsPager(readPage, scope, destination);
  const settled = state.scope === scope;
  return { pager, state, settled, rows: settled ? state.items as MojaPrijavaProjekcija[] : NO_ROWS,
    paging: { counts: state.counts, hasMore: settled && state.hasMore, loadingMore: settled && state.loadingMore, moreError: settled && state.moreError,
      onLoadMore: () => { void pager.loadMore(); } } satisfies ApplicationsPaging };
}
function pricedOffer(draft: OfferEdit): OfferEdit {
  const people = draft.people;
  const price = draft.pricing.rezimCene === 'MY_PRICE'
    ? String(fixedApplicationPrice(draft.pricing, /^\d+$/.test(people) ? Number(people) : NaN) ?? '') : draft.price;
  return { ...draft, people, price };
}
const changedOffer = (draft: OfferEdit | null, original: OfferEdit | null) => !!draft && !!original &&
  (draft.price !== original.price || draft.people !== original.people || draft.note !== original.note);
const errors: Readonly<Record<string, string>> = { ...applicationSelectionErrors,
  FORBIDDEN: 'Ova prijava nije dostupna na ovom nalogu.', RESPONSE_NOT_OWNED: 'Ova prijava nije dostupna na ovom nalogu.',
  RESPONSE_NOT_WITHDRAWABLE: 'Prijavu trenutno ne možete da povučete. Osvežite listu da vidite trenutno stanje.',
  RESPONSE_NOT_AWAITING_REVIEW: 'Prijava je u međuvremenu promenjena. Osvežite listu.',
  RESPONSE_ALREADY_CURRENT: 'Prijava je već ažurirana. Osvežite listu.',
  INVALID_PROPOSED_WINDOW: 'Taj termin nije prihvaćen. Otvorite prijavu i izaberite drugi termin.',
  APPLICATION_PROVIDER_DECLARATION_REQUIRED: 'Izaberite u kom svojstvu pružate ovu uslugu.',
  PROVIDER_CAPACITY_STALE: 'Svojstvo pružaoca se promenilo. Ponovo pregledajte prijavu.',
  APPLICATION_CATEGORY_REQUIRED: 'Kategorija zadatka nije dostupna. Osvežite prijavu.',
  SCOPE_NOTE_TOO_LONG: 'Napomena može imati najviše 1.200 znakova.',
};
const unknown = () => ({ ok: false as const, kod: 'APPLICATION_OUTCOME_UNKNOWN', poruka: 'Ne znamo da li je radnja uspela. Osvežite listu pa pokušajte ponovo.' });
const identity = (p: MojaPrijavaProjekcija) => `${p.prijavaId}:${p.potrebaId}:${p.potrebaRevizija}:${p.prijavaRevizija}:${p.prijavaVerzija}:${p.stanje}:${p.coreRetention?.completedAt ?? ''}`;
const samePending = (a: Pending | null, b: Pending | null) => !!a && !!b && a.intent.command === b.intent.command;
const withdrawal = (pending: Pending) => pending.intent.kind === 'withdraw' || pending.intent.command.akcija === 'WITHDRAW';
function observed(pending: Pending, row: ApplicationCommandState) {
  if (!sameId(row.applicationId, pending.row.prijavaId) || !sameId(row.needId, pending.row.potrebaId)) return false;
  if (row.coreRetention || pending.row.coreRetention || !pending.row.cena) return false;
  // The exact persisted row establishes withdrawal. UPDATE/KEEP also require
  // the command receipt; a coincidentally similar offer never proves replay.
  if (withdrawal(pending)) return row.status === 'WITHDRAWN' && row.version >= pending.row.prijavaVerzija;
  const update = pending.intent.kind === 'resolve' && pending.intent.command.akcija === 'UPDATE' ? pending.intent.command : null;
  const sameInstant = (actual: string | null, expected: string | null | undefined) => expected === null
    ? actual === null : actual !== null && calendarInstant(expected) !== null && calendarInstant(actual) === calendarInstant(expected);
  // A later Need edit/closure changes today's projection, not whether this
  // version was saved against the reviewed revision. The list still displays
  // the server's current lifecycle; it cannot settle this command.
  return pending.result === 'receipt' && row.version === pending.row.prijavaVerzija + 1 &&
    row.submittedNeedRevision === pending.row.potrebaRevizija &&
    row.priceRsd === (update ? update.cenaRsd : pending.row.cena.iznos) &&
    row.priceBasis === pending.expectedPriceBasis &&
    (pending.intent.kind !== 'resolve' || pending.intent.command.executionScope === undefined || row.executionScope === pending.intent.command.executionScope) &&
    row.coveredSlots === (update ? update.pokrivenaMesta : pending.row.pokrivaMesta) &&
    row.scopeNote === (update ? update.napomena : pending.row.napomena) &&
    (!update || sameInstant(row.proposedStartAt, update.predlozeniPocetak) && sameInstant(row.proposedEndAt, update.predlozeniKraj));
}
export default function MojePrijave() {
  const izvor = useIzvor();
  const { user, accountRevision } = useSesija();
  return <OwnedMojePrijave key={`${user?.id ?? ''}:${accountRevision}`} izvor={izvor} accountId={user?.id} accountRevision={accountRevision} />;
}

function OwnedMojePrijave({ izvor, accountId, accountRevision }: { izvor: Izvor; accountId: string | undefined; accountRevision: number }) {
  const router = useRouter();
  // "Zadatak je izmenjen — proveri svoju prijavu" used to land on the list and stop there, leaving
  // the person to find which of their applications it meant. The notification knows; it now says.
  const params = useLocalSearchParams<{ prijavaId?: string | string[]; nova?: string | string[] }>();
  const named = typeof params.prijavaId === 'string' ? params.prijavaId : null;
  // The receipt of an application that has just been sent opens this list with `nova=1` (the approved draft U8): that application is marked once, for
  // this visit ("Poslata · upravo"). A notification names an application without it, and then nothing is marked.
  const justSent = params.nova === '1';
  const landing = useRef<string | null>(null);
  const askedLanding = useRef<string | null>(null);
  const [focusId, setFocusId] = useState<string | null>(null);
  const [freshId, setFreshId] = useState<string | null>(null);
  // A named application is not necessarily on the first page, so read until it is met.
  const [landingActive, setLandingActive] = useState(false);
  // Async commands and lifecycle listeners use the lease; render reads the published snapshot.
  const [session, setSession] = useState(newSession);
  const lease = useRef<Session>({ ...session });
  const publish = useCallback(() => setSession({ ...lease.current, pending: lease.current.pending ? { ...lease.current.pending } : null }), []);
  const [resume, setResume] = useState(0);
  // A destination named by a notification takes precedence over a retained filter: the one set that holds every application is "Sve".
  useEffect(() => {
    landing.current = named; askedLanding.current = null;
    // Navigation owns the destination; settle its visible marks after commit while the landing effect can see it now.
    let active = true;
    queueMicrotask(() => {
      if (!active || landing.current !== named) return;
      setFocusId(null); setFreshId(null);
      // A named destination waits for the person's decision while another offer has unsaved edits.
      // Changing the set now would hide that editor before the question appears.
      if (named && !(lease.current.expanded !== named && changedOffer(lease.current.draft, lease.current.original))) {
        lease.current.tab = 'all'; setLandingActive(true); publish();
      } else { setLandingActive(false); publish(); }
    });
    return () => { active = false; };
  }, [named, publish]);
  const confirmation = useConfirmSheet(), retireConfirmation = confirmation.close, askConfirmation = confirmation.ask;
  const paged = usePagedApplications(izvor, session.tab, landingActive ? named : null);
  const pager = paged.pager;
  const accountCurrent = useCallback(() => !!accountId && sesijaSada().user?.id === accountId &&
    sesijaSada().accountRevision === accountRevision, [accountId, accountRevision]);
  // Every retirement below also makes an open withdrawal question stale (its answer checks `editRevision`), so the
  // question leaves the screen with it instead of waiting there as a button that no longer does anything.
  const clearEdit = useCallback(() => { lease.current.draft = null; lease.current.original = null; lease.current.draftFor = null;
    lease.current.editRevision++; lease.current.message = null; }, []);
  const clearReview = useCallback(() => { lease.current.expanded = null; lease.current.capacityReview=null; clearEdit(); lease.current.editingLoading = false;
    retireConfirmation(); }, [clearEdit, retireConfirmation]);
  // A focus/read transition retires old callbacks and open questions, but keeps a loaded edit on this account.
  // Its current row and revision are checked again before the edit can be sent.
  const retireReview = useCallback(() => { if (!lease.current.draft) { lease.current.expanded = null; lease.current.original = null; lease.current.draftFor = null; }
    lease.current.capacityReview=null; lease.current.editRevision++; lease.current.editingLoading = false; lease.current.message = null; retireConfirmation();
  }, [retireConfirmation]);
  useFocusEffect(useCallback(() => {
    lease.current.focused = true; lease.current.token++; retireReview(); publish();
    return () => { lease.current.focused = false; lease.current.token++; lease.current.readRevision++; lease.current.reading = false; retireReview(); setFreshId(null); publish(); };
  }, [retireReview, publish]));
  useEffect(() => {
    const subscription = AppState.addEventListener('change', state => {
      const active = state === 'active';
      if (lease.current.active === active) return;
      lease.current.active = active; lease.current.token++; lease.current.readRevision++; lease.current.reading = false; retireReview();
      publish();
      if (active) setResume(v => v + 1);
    });
    return () => subscription.remove();
  }, [retireReview, publish]);
  const read = useCallback(async (): Promise<Ishod<Loaded>> => {
    const generation = ++lease.current.readRevision, token = lease.current.token; lease.current.reading = true; retireReview(); publish();
    void resume; // Returning from the background starts a fresh editor read.
    const owned = () => lease.current.focused && lease.current.active && token === lease.current.token && generation === lease.current.readRevision && accountCurrent();
    const pending = lease.current.pending && !lease.current.pending.inFlight ? lease.current.pending : null;
    if (pending) lease.current.pending!.reconciled = false;
    const hard = lease.current.hardReload; lease.current.hardReload = false;
    try {
      const [, named] = await Promise.all([
        // The first page of the shown set is the read. Rows live in the pager.
        boundedApplicationSelectionRead(pager.reload(hard ? 'keep' : 'auto')).then(fresh => { if (!fresh) throw new Error('APPLICATIONS_PAGE_NOT_READ'); }),
        pending ? readApplicationCommandState(pending.row) : Promise.resolve(null),
      ]);
      if (!owned()) return { ok: false, kod: 'STALE_READ', poruka: 'Učitajte trenutne prijave.' };
      let notice: string | null = null;
      if (pending && lease.current.pending === pending && !pending.inFlight && named) {
        lease.current.pending!.reconciled = named.ok;
        publish();
        if (!named.ok) notice = 'Ne možemo da vidimo trenutno stanje ove prijave. Osvežite listu pre nove radnje.';
        else if (named.podatak.coreRetention) {
          // The same owned response is now retained history. Its deleted terms
          // cannot confirm an old edit, and must not keep an edit/retry loop open.
          notice = errors.AGREEMENT_CONTENT_EXPIRED;
          lease.current.pending = null; clearReview(); publish();
        } else if (observed(pending, named.podatak)) {
          // What happened is said once, in the app's one bar, and only after the readback confirmed it (a tick belongs to an outcome).
          // Neither command has an undo, so the bar carries no "Vratite".
          poruka.show({ text: withdrawal(pending) ? 'Prijava je povučena.' : 'Prijava je ažurirana prema izmenjenom zadatku.', confirmed: true });
          lease.current.pending = null; clearReview(); publish();
        } else if (pending.result === 'receipt') notice = 'Radnja je uspela, ali je prijava u međuvremenu promenjena. Pregledajte je ponovo.';
      }
      return { ok: true, podatak: { notice } };
    // The failure's cause is not known here, so the words do not guess one (verify r4b item B).
    } catch { return owned()
      ? { ok: false, kod: 'READ_FAILED', poruka: 'Pokušajte ponovo za trenutak.' }
      : { ok: false, kod: 'STALE_READ', poruka: 'Učitajte trenutne prijave.' }; }
    finally { if (generation === lease.current.readRevision) lease.current.reading = false; }
  // Resume retires the hook's old owner and reads before showing actions.
  }, [accountCurrent, retireReview, clearReview, resume, pager, publish]);
  const editor = useOwnedEditor(read), data = editor.data;
  const refreshEditor = editor.refresh;
  const refreshIncoming = useCallback(async () => {
    if (!accountCurrent() || !lease.current.focused || !lease.current.active || lease.current.pending?.inFlight) return;
    // Reuse the command-aware read; keep the visible page and unsaved offer.
    // A changed server revision retires its old review without replacing the draft.
    lease.current.hardReload = true;
    await refreshEditor();
  }, [accountCurrent, refreshEditor]);
  useAgreementIncomingRefresh({ accountId: accountId ?? '', accountRevision, agreementId: null,
    enabled: !!accountId && izvor.poreklo === 'supabase' && !editor.busy && !session.pending?.inFlight,
    source: izvor, refresh: refreshIncoming });
  const shownRows = paged.rows;
  // A named row opens once its owned read arrives. An already edited offer stays visible
  // until the person chooses whether to open a different named application.
  useEffect(() => {
    const id = landing.current;
    if (!id || editor.loading || !lease.current.focused || !lease.current.active || !accountCurrent()) return;
    if (lease.current.expanded !== id && changedOffer(lease.current.draft, lease.current.original)) {
      if (askedLanding.current === id) return;
      askedLanding.current = id;
      const review = lease.current.editRevision;
      askConfirmation({ title: 'Otvoriti drugu prijavu?',
        message: 'Nesačuvane izmene ove prijave biće odbačene pre otvaranja tražene prijave.',
        cancelLabel: 'Nastavite uređivanje', confirmLabel: 'Odbacite i otvorite', tone: 'danger',
        onCancel: () => {
          if (landing.current !== id) return;
          askedLanding.current = null;
          // A read, blur or account change retires the question, not the destination.
          if (lease.current.editRevision === review && lease.current.focused && lease.current.active && accountCurrent()) {
            landing.current = null; setLandingActive(false);
          }
        },
        onConfirm: () => {
          if (landing.current !== id || lease.current.editRevision !== review || !lease.current.focused || !lease.current.active || !accountCurrent()) return;
          askedLanding.current = null; clearReview();
          lease.current.tab = 'all'; setLandingActive(true);
          publish();
        } });
      return;
    }
    const row = shownRows.find(row => row.prijavaId === id);
    if (!row) return;
    // A new explicit destination takes precedence over a retained filter. Consume it once:
    // later tab choices and closing the review remain the person's own decisions.
    if (lease.current.tab !== 'all' && lease.current.tab !== applicationSection(row)) lease.current.tab = 'all';
    if (lease.current.expanded !== id) clearReview();
    landing.current = null; askedLanding.current = null; lease.current.expanded = id;
    setFocusId(id); setFreshId(justSent ? id : null); setLandingActive(false); publish();
  }, [data, named, justSent, editor.loading, accountCurrent, shownRows, session.editRevision, clearReview, askConfirmation, publish]);
  const token = session.token, revision = session.readRevision, editRevision = session.editRevision;
  const current = () => lease.current.focused && lease.current.active && token === lease.current.token && revision === lease.current.readRevision && accountCurrent();
  const rowCurrent = (p: MojaPrijavaProjekcija) => current() && shownRows.some(row => identity(row) === identity(p));
  const idle = () => !lease.current.reading && !lease.current.pending && !editor.busy && !editor.uncertain && !lease.current.editingLoading;
  const refresh = () => { if (current() && !lease.current.reading && !lease.current.pending?.inFlight) { lease.current.hardReload = true; void editor.refresh(); } };
  const perform = (pending: Pending) => {
    if (!current() || !data || lease.current.reading || pending.inFlight || editor.busy || editor.uncertain ||
        lease.current.pending && (lease.current.pending !== pending || !pending.reconciled)) return;
    void editor.save(async () => {
      lease.current.pending = pending; pending.inFlight = true; pending.reconciled = false; lease.current.message = null; publish();
      let result: Ishod<unknown>;
      try {
        // A timeout bounds waiting, not server execution. After an owned read
        // the exact immutable idempotent command is the only retry allowed.
        const raw = await boundedApplicationSelectionRead<Ishod<unknown>>(pending.intent.kind === 'withdraw'
          ? izvor.povuciPrijavu(pending.intent.command) : ru4Production.resolveChangedApplication(pending.intent.command));
        if (!raw.ok) result = Object.prototype.hasOwnProperty.call(errors, raw.kod)
          ? { ok: false, kod: raw.kod, poruka: errors[raw.kod] } : unknown();
        else {
          const receipt = raw.podatak as { stanje?: string; status?: string; verzija?: number; version?: number; priceBasis?: 'TOTAL' | 'HOURLY'; executionScope?: 'ON_SITE' | 'REMOTE' };
          const status = pending.intent.kind === 'withdraw' ? receipt?.stanje : receipt?.status;
          const version = pending.intent.kind === 'withdraw' ? receipt?.verzija : receipt?.version;
          result = positiveInteger(version) && version === pending.row.prijavaVerzija + (withdrawal(pending) ? 0 : 1) &&
            status === (withdrawal(pending) ? 'WITHDRAWN' : 'SUBMITTED') &&
            (withdrawal(pending) || receipt.priceBasis === pending.expectedPriceBasis &&
              (pending.intent.kind !== 'resolve' || receipt.executionScope === pending.intent.command.executionScope)) ? { ok: true, podatak: null } : unknown();
        }
      } catch { result = unknown(); }
      finally { pending.inFlight = false; }
      if (!accountCurrent() || lease.current.pending !== pending) return unknown();
      pending.result = result.ok ? 'receipt' : result.kod === 'APPLICATION_OUTCOME_UNKNOWN' ? 'unknown' : 'rejected';
      pending.code = result.ok ? null : result.kod;
      if (lease.current.focused && lease.current.active) publish();
      if (!lease.current.focused || !lease.current.active || token !== lease.current.token) return unknown();
      if (!result.ok) return result;
      const fresh = await read();
      if (!fresh.ok) return { ok: false, kod: 'APPLICATION_REFRESH_REQUIRED', poruka: 'Radnja je uspela, ali se lista nije osvežila. Osvežite je.' };
      // A command moves an application between sections: the sets that are not shown are read again as new when they are asked for.
      pager.forgetOtherSets();
      return fresh;
    });
  };
  const makeIntent = async (p: MojaPrijavaProjekcija, action: 'KEEP' | 'UPDATE' | 'WITHDRAW') => {
    // Withdrawal's dialog captures and checks its own review revision. An explicit discard may
    // retire another row's edit before that question opens, so only KEEP/UPDATE use this render's revision.
    if (!rowCurrent(p) || !idle() || action !== 'WITHDRAW' && editRevision !== lease.current.editRevision) return;
    if (p.coreRetention || !p.cena) { lease.current.message = errors.AGREEMENT_CONTENT_EXPIRED; publish(); return; }
    const stale = p.stanje === 'STALE_REVIEW_REQUIRED';
    if (stale && lease.current.expanded !== p.prijavaId || !stale && (action !== 'WITHDRAW' || !p.mozePovuci)) return;
    const draft = lease.current.draft ? pricedOffer(lease.current.draft) : null;
    if (action === 'KEEP' && p.osnovaCene !== 'TOTAL' && p.osnovaCene !== 'HOURLY') {
      lease.current.message = 'Osnovica ranije cene nije potvrđena. Pregledajte cenu i broj ljudi, pa potvrdite ažuriranu prijavu.';
      publish(); return;
    }
    if (action === 'UPDATE') {
      if (!draft) return;
      if (lease.current.draftFor !== identity(p)) { lease.current.message = 'Prijava se promenila tokom uređivanja. Sačuvajte svoj tekst, pa započnite novi pregled.';
        publish(); return; }
      const price = /^\d+$/.test(draft.price) ? Number(draft.price) : NaN, people = /^\d+$/.test(draft.people) ? Number(draft.people) : NaN;
      if (positiveInteger(people) && people <= draft.pricing.pokrivenost.ukupno && draft.pricing.rezimCene === 'MY_PRICE'
        && fixedApplicationPrice(draft.pricing, people) === null) {
        lease.current.message = 'Cena za ovaj broj ljudi mora biti najmanje 1 RSD. Proverite broj ljudi.'; publish(); return;
      }
      if (!positiveInteger(price) || !positiveInteger(people)) { lease.current.message = 'Unesite cenu u dinarima i broj ljudi, bez decimala.'; publish(); return; }
      if (people > draft!.pricing.pokrivenost.ukupno) { lease.current.message = `Možete da prijavite najviše ${draft!.pricing.pokrivenost.ukupno}.`; publish(); return; }
      // Existing RU4 SQL limit, not a new UI/business policy.
      if (Array.from(draft.note.trim()).length > 1200) { lease.current.message = errors.SCOPE_NOTE_TOO_LONG; publish(); return; }
    }
    let capacity = lease.current.capacityReview?.forRow===identity(p) ? lease.current.capacityReview : null;
    if (action!=='WITHDRAW' && !capacity) {
      const generation=lease.current.editRevision;
      lease.current.editingLoading=true;lease.current.message=null;publish();
      try {
        const answer=await readStaleApplicationCapacity(p);
        if (!rowCurrent(p) || generation!==lease.current.editRevision) return;
        if (!answer.ok) {lease.current.message='Ne možemo da proverimo svojstvo pružaoca. Osvežite prijavu.';return;}
        capacity={forRow:identity(p),facts:answer.podatak};lease.current.capacityReview=capacity;
      } catch {
        if (rowCurrent(p) && generation===lease.current.editRevision) lease.current.message='Ne možemo da proverimo svojstvo pružaoca. Osvežite prijavu.';
        return;
      } finally {
        if (generation===lease.current.editRevision) {lease.current.editingLoading=false;if(current())publish();}
      }
    }
    if (action!=='WITHDRAW' && (!capacity || capacity.facts.capacity==='UNKNOWN' && !capacity.chosen)) {
      lease.current.message='Izaberite u kom svojstvu pružate ovu uslugu.';publish();return;
    }
    if (action!=='WITHDRAW' && capacity?.facts.matchingExecutionScopes!==undefined && (!capacity.executionScope || !capacity.facts.matchingExecutionScopes.includes(capacity.executionScope))) {
      lease.current.message=capacity.facts.matchingExecutionScopes.length?'Izaberite način izvršenja zadatka.':'Trenutno nema dostupnog načina izvršenja za ovu prijavu.';publish();return;
    }
    const intent: Intent = stale ? { kind: 'resolve', command: Object.freeze({ prijavaId: p.prijavaId, potrebaId: p.potrebaId,
      ocekivanaVerzija: p.prijavaVerzija, ocekivanaPotrebaRevizija: p.potrebaRevizija, akcija: action,
      clientRequestId: noviZahtevId(`prijava-${action.toLowerCase()}`),
      ...(action!=='WITHDRAW' && capacity ? {capacityReview:{categoryId:capacity.facts.categoryId,revision:capacity.facts.revision},...(capacity.chosen?{providerCapacity:capacity.chosen}:{}),...(capacity.executionScope?{executionScope:capacity.executionScope}:{})} : {}),
      pokrivenaMesta: action === 'UPDATE' ? Number(draft!.people) : null, cenaRsd: action === 'UPDATE' ? Number(draft!.price) : null,
      napomena: action === 'UPDATE' ? draft!.note.trim() : null,
      predlozeniPocetak: action === 'UPDATE' ? draft!.start : null, predlozeniKraj: action === 'UPDATE' ? draft!.end : null }) }
      : { kind: 'withdraw', command: Object.freeze({ prijavaId: p.prijavaId, potrebaRevizija: p.potrebaRevizija,
        prijavaVerzija: p.prijavaVerzija, clientRequestId: noviZahtevId('povuci-prijavu'), razlog: null }) };
    perform({ expectedPriceBasis: action === 'UPDATE'
      ? draft!.pricing.rezimCene === 'MY_PRICE' && draft!.pricing.osnovaCene === 'HOURLY' ? 'HOURLY' : 'TOTAL'
      : p.osnovaCene === 'HOURLY' ? 'HOURLY' : 'TOTAL', intent, row: p, inFlight: false, reconciled: false, result: null, code: null });
  };
  const discardIfDirty = (next: () => void) => {
    if (!current()) return;
    if (!changedOffer(lease.current.draft, lease.current.original)) { next(); return; }
    const review = lease.current.editRevision;
    confirmation.ask({ title: 'Odbaciti izmene prijave?', message: 'Uneta cena, broj ljudi ili napomena neće biti sačuvani.',
      cancelLabel: 'Nastavite uređivanje', confirmLabel: 'Odbacite izmene', tone: 'danger',
      onConfirm: () => { if (current() && review === lease.current.editRevision) next(); } });
  };
  const withdraw = (p: MojaPrijavaProjekcija) => {
    if (!rowCurrent(p) || !idle() || p.coreRetention || !p.mozePovuci) return;
    discardIfDirty(() => {
      if (!rowCurrent(p) || !idle()) return;
      if (lease.current.draft) { clearReview(); publish(); }
      const review = lease.current.editRevision;
      // The card shows the title without its stored wrapping quotes; the dialog names the same task the same way.
      // The question names the task and says what follows for the other person and for the worker (plan 2.3): no reason is asked.
      confirmation.ask({ title: 'Povući prijavu?',
        message: `Osoba koja je objavila zadatak više neće videti Vašu ponudu za „${readableTitle(p.naslov)}”. Povlačenje je konačno; na ovaj zadatak se nećete moći ponovo prijaviti.`,
        cancelLabel: 'Zadržite prijavu', confirmLabel: 'Povucite prijavu', tone: 'danger', onConfirm: () => {
          if (review === lease.current.editRevision) makeIntent(p, 'WITHDRAW');
        } });
    });
  };
  const edit = async (p: MojaPrijavaProjekcija) => {
    if (!rowCurrent(p) || !idle() || lease.current.expanded !== p.prijavaId) return;
    if (p.coreRetention || !p.cena) { lease.current.message = errors.AGREEMENT_CONTENT_EXPIRED; publish(); return; }
    const generation = ++lease.current.editRevision; lease.current.editingLoading = true; lease.current.message = null; publish();
    try {
      const result = await readExistingApplicationInterval(p);
      if (!rowCurrent(p) || generation !== lease.current.editRevision) return;
      if (result.ok) { const offer = pricedOffer({ price: String(p.cena.iznos), people: String(p.pokrivaMesta), note: p.napomena, ...result.podatak });
        lease.current.draft = offer; lease.current.original = offer; lease.current.draftFor = identity(p); }
      else lease.current.message = 'Ne možemo da prikažemo termin i cenu prijave. Osvežite prijave pa pokušajte ponovo.';
    } catch { if (current() && generation === lease.current.editRevision) lease.current.message = 'Termin i cena nisu učitani. Osvežite prijave pre izmene.'; }
    finally { if (generation === lease.current.editRevision) { lease.current.editingLoading = false; if (current()) publish(); } }
  };
  const navigate = (path: '/zadaci' | '/profil') => discardIfDirty(() => { clearReview(); router.navigate(path); });
  const leaveScreen = () => { clearReview(); if (router.canGoBack()) router.back(); else router.dismissTo('/'); };
  useEffect(() => {
    const back = BackHandler.addEventListener('hardwareBackPress', () => {
      if (!current() || !changedOffer(lease.current.draft, lease.current.original)) return false;
      discardIfDirty(leaveScreen); return true;
    });
    return () => back.remove();
  });
  const pending = session.pending, visible = session.focused && session.active && accountCurrent();
  const editedRow = session.expanded ? shownRows.find(p => p.prijavaId === session.expanded) : null;
  useEffect(() => {
    if (editedRow?.coreRetention && accountCurrent() && lease.current.expanded === editedRow.prijavaId) {
      clearReview(); publish();
    }
  }, [editedRow, accountCurrent, clearReview, publish]);
  const draftStale = !!session.draft && (!editedRow || session.draftFor !== identity(editedRow));
  // Paged: nothing of another set is shown under this tab's title, a refresh keeps what is on screen, and a destination that is not in the shown set is never called missing.
  const reading = !session.focused || !session.active || !paged.settled || paged.state.loading || (editor.loading && shownRows.length === 0);
  const wholeSetKnown = paged.settled && session.tab === 'all' && !paged.state.loading && !paged.state.hasMore && !paged.state.loadingMore;
  return <><MyApplicationsPresentation rows={visible ? shownRows : []} loading={reading} paging={paged.paging}
    refreshing={!reading && (editor.loading || paged.state.refreshing)}
    unavailable={!data || (paged.settled && paged.state.error)} message={session.message ?? editor.error} notice={data?.notice ?? null}
    tab={session.tab} onTab={tab => { if (current() && tab !== lease.current.tab) discardIfDirty(() => { clearReview(); lease.current.tab = tab; publish(); }); }}
    focusId={visible ? focusId : null} freshId={visible ? freshId : null} requestedId={visible && wholeSetKnown ? named : null}
    expanded={visible ? session.expanded : null} draft={visible ? session.draft : null} draftStale={visible && draftStale}
    busy={editor.busy || !!pending?.inFlight}
    editingLoading={session.editingLoading} pending={!!pending}
    pendingAction={pending ? withdrawal(pending) ? 'withdraw' : pending.intent.kind === 'resolve' && pending.intent.command.akcija === 'UPDATE' ? 'update' : 'keep' : null}
    canRetry={!!pending?.reconciled && !editor.uncertain && pending.result === 'unknown'}
    canReset={!!pending?.reconciled && !editor.uncertain && (pending.result === 'rejected' || pending.result === 'receipt')}
    onRefresh={refresh} onExplore={() => navigate('/zadaci')} onProfile={() => navigate('/profil')}
    onBack={() => discardIfDirty(leaveScreen)}
    onReview={p => { if (rowCurrent(p) && idle() && !p.coreRetention) discardIfDirty(() => { clearReview(); lease.current.expanded = p.prijavaId; publish(); }); }}
    onClose={() => { if (current() && !lease.current.pending) discardIfDirty(() => { clearReview(); publish(); }); }} onEdit={p => void edit(p)}
    onChange={draft => { if (current() && idle() && editRevision === lease.current.editRevision && lease.current.draft) { lease.current.draft = pricedOffer({ ...lease.current.draft, price: draft.price, people: draft.people, note: draft.note }); lease.current.editRevision++; lease.current.message = null; publish(); } }}
    onCancelEdit={() => { if (current() && idle()) discardIfDirty(() => { clearEdit(); publish(); }); }}
    askProviderCapacity={!!editedRow && session.capacityReview?.forRow===identity(editedRow) && session.capacityReview.facts.capacity==='UNKNOWN'}
    providerCapacity={session.capacityReview?.chosen}
    onProviderCapacity={value=>{if(current() && idle() && editedRow && lease.current.capacityReview?.forRow===identity(editedRow) && lease.current.capacityReview.facts.capacity==='UNKNOWN') {lease.current.capacityReview={...lease.current.capacityReview,chosen:value};lease.current.message=null;publish();}}}
    executionScopes={editedRow && session.capacityReview?.forRow===identity(editedRow) && session.capacityReview.facts.matchingExecutionScopes!==undefined
      ? session.capacityReview.facts.matchingExecutionScopes : undefined}
    executionScope={editedRow && session.capacityReview?.forRow===identity(editedRow)?session.capacityReview.executionScope:undefined}
    onExecutionScope={value=>{if(current() && idle() && editedRow && lease.current.capacityReview?.forRow===identity(editedRow) && lease.current.capacityReview.facts.matchingExecutionScopes?.includes(value)){lease.current.capacityReview={...lease.current.capacityReview,executionScope:value};lease.current.message=null;publish();}}}
    onKeep={p => void makeIntent(p, 'KEEP')} onUpdate={p => void makeIntent(p, 'UPDATE')} onWithdraw={withdraw}
    onAgreement={p => { if (rowCurrent(p) && !lease.current.pending && p.stanje === 'SELECTED' && p.dogovorId)
      discardIfDirty(() => { clearReview(); router.push(`/dogovor/${p.dogovorId}` as any); }); }}
    onMessage={p => { if (rowCurrent(p) && !lease.current.pending) discardIfDirty(() => { clearReview(); router.push({ pathname: '/razgovor-prijave', params: { responseId: p.prijavaId, title: readableTitle(p.naslov) } } as any); }); }}
    onTask={p => { if (rowCurrent(p) && !lease.current.pending) discardIfDirty(() => { clearReview(); router.push({ pathname: '/prilike/[id]', params: { id: p.potrebaId } }); }); }}
    onRetry={() => { if (pending?.result === 'unknown' && samePending(pending, lease.current.pending)) perform(lease.current.pending!); }}
    onReset={() => { if (current() && samePending(pending, lease.current.pending) && pending?.reconciled && (pending.result === 'rejected' || pending.result === 'receipt') && !editor.busy && !editor.uncertain) {
      discardIfDirty(() => { lease.current.pending = null; clearReview(); publish(); });
    } }} />{confirmation.sheet}</>;
}
