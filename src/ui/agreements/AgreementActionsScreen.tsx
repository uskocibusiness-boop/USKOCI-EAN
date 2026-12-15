import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { AppState, BackHandler } from 'react-native';
import AsyncStorage from '../../data/appStorage';
import { router, useFocusEffect } from 'expo-router';
import type { AgreementChangeTerms } from '../../data/agreementClientService';
import { sesijaSada, useSesija } from '../../store/sesija';

import { noviUuidZahtevId } from '../../lib/idempotencija';
import { calendarInstant } from '../../lib/calendarTime';
import { DOGOVORENA_ZONA } from '../../lib/dogovorenoVreme';
import { civilInstant, zonedParts } from '../calendar/calendarPresentation';
import { AgreementActionsPresentation, type AgreementActionForm } from './AgreementActionsPresentation';
import { AgreementActionsController, type AgreementActionsState } from './AgreementActionsController';
import { MutualCancelSection } from './MutualCancelSection';
import { journalFor, normalizeAgreementCommand, validProposal, type AgreementActionCommand } from './agreementActionsModel';
import { clearAgreementUnsentDraft, readAgreementUnsentDraft, rememberAgreementUnsentDraft, agreementUnsentDraftScope } from './agreementUnsentDraft';
import { useSyncRef } from '../../hooks/useSyncRef';
import { settle } from '../../lib/settle';

type Form = AgreementActionForm;
const initial: AgreementActionsState = { phase: 'LOADING', snapshot: null, journal: null, error: null, message: null, canRetry: false, needsReentry: false };
const CHANGED_TERMS_NOTICE = 'Uslovi Dogovora su se promenili. Proverite uneti predlog u odnosu na nove uslove pre potvrde.';
export function AgreementActionsScreen({ agreementId, start }: {
  agreementId: string;
  /** The form to open as soon as the terms in force have been read (the rows "Izmenite uslove" and "Otkažite Dogovor" of the Dogovor, and the conversation's "···", name one); without it the hub opens. */
  start?: Form['kind'];
}) {
  const { user, accountRevision } = useSesija(), accountId = user?.id ?? '';
  const draftScope = agreementUnsentDraftScope(accountId, accountRevision, agreementId);
  const [state, setState] = useState(initial), [form, setForm] = useState<Form | null>(null);
  const [review, setReview] = useState<AgreementActionCommand | null>(null), [error, setError] = useState<string | null>(null), [epoch, setEpoch] = useState(0);
  const [reasonPolicy, setReasonPolicy] = useState<{ accountId: string; revision: number; agreementId: string; version: number; required: boolean } | null>(null);
  const owner = useRef<object | null>(null), engine = useRef<AgreementActionsController | null>(null), arrived = useRef(false);
  const leaving = useRef(false);
  const foreground = useRef(AppState.currentState !== 'background' && AppState.currentState !== 'inactive');
  const formRef = useRef(form); useSyncRef(formRef, form);
  const reviewRef = useRef(review); useSyncRef(reviewRef, review);
  const reviewBase = useRef(state.snapshot), reviewDraft = useRef<Form | null>(null), submitting = useRef(false);
  const openFormFromState = useCallback((kind: Form['kind'], sourceState: AgreementActionsState, reentry = false) => {
    const termsSnapshot = sourceState.snapshot;
    if (!termsSnapshot || termsSnapshot.coreRetention || sourceState.phase === 'LOADING' || sourceState.phase === 'SENDING'
      || submitting.current || formRef.current || reviewRef.current) return;
    if (reentry ? !sourceState.journal || !sourceState.canRetry || sourceState.journal.kind !== kind
      : sourceState.phase !== 'READY' || !(kind === 'PROPOSE' ? termsSnapshot.actions.canProposeChange && termsSnapshot.terms : termsSnapshot.actions.canCancel)) return;
    const zone = DOGOVORENA_ZONA, terms = termsSnapshot.terms;
    const start = terms?.startsAt ? zonedParts(new Date(terms.startsAt), zone) : { date: '', time: '' };
    const end = terms?.endsAt ? zonedParts(new Date(terms.endsAt), zone) : { date: '', time: '' };
    const next: Form = { token: {}, kind, reentry, key: reentry ? sourceState.journal!.clientRequestId ?? '' : noviUuidZahtevId(),
      price: String(terms?.priceRsd ?? ''), scope: terms?.scopeNote ?? '', reason: '', zone,
      startDate: start.date, startTime: start.time, endDate: end.date, endTime: end.time,
      priceChanged: false, scopeChanged: false, startChanged: false, endChanged: false };
    const saved = !reentry && !sourceState.journal ? readAgreementUnsentDraft(draftScope) : null;
    if (saved && saved.form.kind !== kind) clearAgreementUnsentDraft(draftScope);
    if (saved?.form.kind === kind) {
      // Keep only what the person typed. An unchanged field always displays the fresh accepted terms.
      next.reason = saved.form.reason;
      if (kind === 'PROPOSE') {
        if (saved.form.priceChanged) { next.price = saved.form.price; next.priceChanged = true; }
        if (saved.form.scopeChanged) { next.scope = saved.form.scope; next.scopeChanged = true; }
        if (saved.form.startChanged) {
          next.startDate = saved.form.startDate; next.startTime = saved.form.startTime; next.startChanged = true;
        }
        if (saved.form.endChanged) {
          next.endDate = saved.form.endDate; next.endTime = saved.form.endTime; next.endChanged = true;
        }
      }
    }
    formRef.current = next; setForm(next);
    const versionChanged = !!saved && saved.form.kind === kind && saved.agreementVersion !== termsSnapshot.agreementVersion;
    setError(versionChanged ? CHANGED_TERMS_NOTICE : null);
  }, [draftScope]);
  useFocusEffect(useCallback(() => {
    const scope = {}; owner.current = scope; leaving.current = false; submitting.current = false; arrived.current = false; reviewDraft.current = null;
    formRef.current = null; reviewRef.current = null;
    setState(initial); setForm(null); setReview(null); setError(null); setReasonPolicy(null);
    const current = () => owner.current === scope && !['background','inactive'].includes(AppState.currentState ?? '')
      && sesijaSada().user?.id === accountId && sesijaSada().accountRevision === accountRevision;
    const controller = new AgreementActionsController({ agreementId, account: { accountId, accountRevision }, current, storage: AsyncStorage });
    engine.current = controller;
    controller.subscribe(() => {
      if (!current()) return;
      const nextState = controller.snapshot();
      setState(nextState);
      if (nextState.snapshot?.coreRetention) {
        // The authoritative retained read closes any stale unsent editor. A
        // dispatched command keeps its opaque journal until explicit recovery.
        formRef.current = null; reviewRef.current = null; reviewDraft.current = null;
        setForm(null); setReview(null); setError(null); clearAgreementUnsentDraft(draftScope);
        arrived.current = true; return;
      }
      // The controller's READY notification owns the arriving form. It is already
      // fenced to this focus/account and avoids a second render after READY.
      if (arrived.current || nextState.phase !== 'READY' || !nextState.snapshot || formRef.current || reviewRef.current) return;
      const cached = readAgreementUnsentDraft(draftScope);
      // The cancellation entry must show both options even when a prior change was left unfinished.
      const kind = start === 'CANCEL' ? undefined : start ?? cached?.form.kind;
      if (!kind) return;
      arrived.current = true;
      openFormFromState(kind, nextState);
    }); void controller.load();
    const listener = AppState.addEventListener('change', next => {
      if (leaving.current) return;
      const active = next === 'active';
      if (foreground.current === active) return;
      foreground.current = active;
      if (!active) { controller.dispose(); owner.current = null; }
      else setEpoch(value => value + 1);
    });
    return () => { listener.remove(); controller.dispose(); if (owner.current === scope) owner.current = null; if (engine.current === controller) engine.current = null; };
  }, [agreementId, accountId, accountRevision, epoch, draftScope, start, openFormFromState]));
  const renderedOwner = owner.current, controller = engine.current;
  const current = () => renderedOwner !== null && owner.current === renderedOwner && engine.current === controller
    && !['background','inactive'].includes(AppState.currentState ?? '') && sesijaSada().user?.id === accountId
    && sesijaSada().accountRevision === accountRevision;
  const busy = state.phase === 'LOADING' || state.phase === 'SENDING', snapshot = state.snapshot;
  const reasonRequired = !reasonPolicy || reasonPolicy.accountId !== accountId || reasonPolicy.revision !== accountRevision
    || reasonPolicy.agreementId !== agreementId || reasonPolicy.version !== snapshot?.agreementVersion || reasonPolicy.required;
  const actionCurrent = () => current() && controller?.snapshot() === state;
  const openForm = (kind: Form['kind'], reentry = false) => {
    if (actionCurrent()) openFormFromState(kind, state, reentry);
  };
  const edit = (patch: Partial<Form>) => {
    if (!current() || busy || !form || formRef.current?.token !== form.token || reviewRef.current) return;
    setForm(previous => previous?.token === form.token ? { ...previous, ...patch } : previous);
  };
  useEffect(() => {
    if (!current()) return;
    // Once sent, only the existing opaque journal may reconcile the business command.
    if (state.journal) { clearAgreementUnsentDraft(draftScope); return; }
    // A failed local journal write has NOT dispatched the command; keep the unsent draft for recovery.
    if (form && !form.reentry && snapshot) {
      const unsent = !!form.reason.trim() || (form.kind === 'PROPOSE'
        && (form.priceChanged || form.scopeChanged || form.startChanged || form.endChanged));
      if (unsent) rememberAgreementUnsentDraft(draftScope, snapshot.agreementVersion, form);
      else clearAgreementUnsentDraft(draftScope);
    }
  }, [form, state.journal, state.phase, snapshot, draftScope]); // eslint-disable-line react-hooks/exhaustive-deps
  const prepare = (command: AgreementActionCommand, fromForm = false) => {
    if (!actionCurrent() || busy || submitting.current || !snapshot || reviewRef.current || (!fromForm && formRef.current)) return;
    const normalized = normalizeAgreementCommand(command);
    if (state.journal && journalFor(normalized).payloadHash !== state.journal.payloadHash) {
      setError('Ranije ste poslali drugačije podatke. Proverite da li je to stiglo pre novog slanja.'); return;
    }
    reviewBase.current = snapshot; reviewDraft.current = fromForm ? formRef.current : null;
    reviewRef.current = normalized; setReview(normalized); formRef.current = null; setForm(null); setError(null);
  };
  const prepareForm = () => {
    if (!form || formRef.current !== form || !current() || busy || !snapshot) return;
    const version = form.reentry ? state.journal!.agreementVersion : snapshot.agreementVersion;
    if (form.kind === 'CANCEL') {
      if (reasonRequired && !form.reason.trim()) { setError('Unesite razlog otkazivanja.'); return; }
      prepare({ kind: 'CANCEL', agreementId, version, reason: reasonRequired || form.reentry ? form.reason : '' }, true); return;
    }
    const patch: { cenaIznos?: number; cenaValuta?: string; obim?: string; pocetakIso?: string; krajIso?: string } = {};
    if (form.priceChanged && (form.reentry || Number(form.price) !== snapshot.terms?.priceRsd)) {
      if (!/^[1-9][0-9]*$/.test(form.price.trim()) || !Number.isSafeInteger(Number(form.price))) { setError('Unesite pozitivan ceo iznos u RSD.'); return; }
      patch.cenaIznos = Number(form.price); patch.cenaValuta = 'RSD';
    }
    if (form.scopeChanged && (form.reentry || form.scope.trim() !== (snapshot.terms?.scopeNote ?? ''))) patch.obim = form.scope;
    if (form.startChanged || form.endChanged) {
      // An endpoint the user did not edit retains its accepted precision. Civil
      // controls show minutes; they must not silently round the other endpoint.
      const start = !form.startChanged && snapshot.terms?.startsAt ? { value: snapshot.terms.startsAt, error: null }
        : civilInstant(form.startDate, form.startTime, form.zone);
      const end = !form.endChanged && snapshot.terms?.endsAt ? { value: snapshot.terms.endsAt, error: null }
        : civilInstant(form.endDate, form.endTime, form.zone);
      if (!start.value || !end.value || calendarInstant(start.value)! >= calendarInstant(end.value)!) { setError(start.error || end.error || 'Kraj mora biti posle početka.'); return; }
      patch.pocetakIso = start.value; patch.krajIso = end.value;
    }
    const value = { dogovorId: agreementId, ocekivanaVerzija: version, clientRequestId: form.key, izmena: patch, razlog: form.reason };
    if (!validProposal(value)) { setError('Izmenite bar jedan podatak. Unesite i početak i kraj termina.'); return; }
    prepare({ kind: 'PROPOSE', value }, true);
  };
  const send = async () => {
    if (!current() || busy || submitting.current || !review || reviewRef.current !== review || controller?.snapshot().snapshot !== reviewBase.current) return;
    submitting.current = true;
    // The controller must commit its existing journal first; only that durable proof retires unsent RAM.
    const committing = controller;
    await settle(async () => { await committing.submit(review); if (current()) { setReview(null); reviewRef.current = null; reviewDraft.current = null; } },
      () => { if (current()) submitting.current = false; });
  };
  const run = (name: 'refresh' | 'retry') => { if (actionCurrent() && !busy && !submitting.current && !formRef.current && !reviewRef.current) void controller?.[name](); };
  // "Prikažite aktuelni Dogovor" shows the Dogovor (plan 3.6; it used to show this hub again): the outcome is acknowledged - the journal
  // is retired and the terms are read once more - and the screen goes back to the Dogovor, which reads itself again on focus. If the
  // read after the acknowledgement does not answer, the screen stays and says so, as before.
  const showAgreement = async () => {
    if (!actionCurrent() || busy || submitting.current || formRef.current || reviewRef.current) return;
    await controller?.acknowledge();
    if (current() && controller?.snapshot().phase === 'READY') back();
  };
  let proposed: AgreementChangeTerms | null = null;
  if (review?.kind === 'PROPOSE' && snapshot?.terms) { const patch = review.value.izmena; proposed = { ...snapshot.terms,
    priceRsd: patch.cenaIznos ?? snapshot.terms.priceRsd, scopeNote: patch.obim ?? snapshot.terms.scopeNote,
    startsAt: patch.pocetakIso ?? snapshot.terms.startsAt, endsAt: patch.krajIso ?? snapshot.terms.endsAt }; }
  else if (review?.kind === 'RESPOND' || review?.kind === 'WITHDRAW') proposed = review.proposal.terms;
  // The screen came from its Dogovor; with no stack under it (a cold start), it goes to that Dogovor.
  const back = () => {
    if (!current()) return;
    // Normal Back is not a discard: keep the scope-fenced, RAM-only unsent draft for return.
    // The journal's writer is disposed and may only be reconciled by its existing receipt.
    leaving.current = true; owner.current = null; controller?.dispose();
    if (engine.current === controller) engine.current = null;
    if (router.canGoBack()) router.back(); else router.replace({ pathname: '/dogovor/[id]', params: { id: agreementId } });
  };
  const closeForm = () => { if (current() && formRef.current === form) { clearAgreementUnsentDraft(draftScope); formRef.current = null; setForm(null); setError(null); } };
  const closeReview = () => { if (current() && reviewRef.current === review && !submitting.current) {
    // The labelled X is explicit abandonment, unlike the system Back.
    if (reviewDraft.current) clearAgreementUnsentDraft(draftScope);
    reviewDraft.current = null; arrived.current = true; reviewRef.current = null; setReview(null); setError(null);
  } };
  const returnFromReview = () => {
    if (!current() || reviewRef.current !== review || submitting.current) return;
    const draft = reviewDraft.current;
    reviewDraft.current = null; reviewRef.current = null; setReview(null);
    if (draft) {
      formRef.current = draft; setForm(draft);
      setError(reviewBase.current && snapshot && reviewBase.current.agreementVersion !== snapshot.agreementVersion
        ? CHANGED_TERMS_NOTICE : null);
    } else { arrived.current = true; setError(null); }
  };
  // A step of the flow is closed by the system Back as by its X, so a typed proposal or reason is never lost to a whole-
  // screen exit; while a command runs, Back waits with the step (review r6).
  const stepBack = useRef<() => boolean>(() => false);
  useSyncRef(stepBack, () => {
    if (leaving.current) return true;
    if (!current()) return false;
    if (!form && !review) { back(); return true; }
    if (!busy && !submitting.current) {
      if (review) returnFromReview();
      else if (form) {
        // Back from the editor goes to the hub without an implicit discard.
        arrived.current = true; formRef.current = null; setForm(null); setError(null);
      }
    }
    return true;
  });
  useFocusEffect(useCallback(() => {
    const subscription = BackHandler.addEventListener('hardwareBackPress', () => stepBack.current());
    return () => subscription.remove();
  }, []));
  const account = useMemo(() => ({ accountId, accountRevision }), [accountId, accountRevision]);
  const mutualCurrent = useCallback(() => sesijaSada().user?.id === accountId && sesijaSada().accountRevision === accountRevision
    && !['background','inactive'].includes(AppState.currentState ?? ''), [accountId, accountRevision]);
  const mutual = snapshot && state.phase === 'READY' && (snapshot.agreementStatus === 'CONFIRMED' || snapshot.agreementStatus === 'CANCELLED')
    ? <MutualCancelSection key={`${accountId}:${accountRevision}:${agreementId}:${snapshot.agreementVersion}:${snapshot.agreementStatus}`} agreementId={agreementId} account={account}
      termsVersion={snapshot.agreementStatus === 'CONFIRMED' ? snapshot.agreementVersion : null} counterpartName={snapshot.counterpartName ?? null}
      current={mutualCurrent} disabled={busy || !!form || !!review} onEnded={() => run('refresh')}
      onState={value => setReasonPolicy(value ? { accountId, revision: accountRevision, agreementId, version: snapshot.agreementVersion, required: value.reasonRequired } : null)}
      onCancelAlone={snapshot.actions.canCancel ? () => openForm('CANCEL') : undefined} />
    : undefined;
  return <AgreementActionsPresentation phase={state.phase} mutual={mutual} snapshot={snapshot} accountId={accountId} error={error || state.error} message={state.message}
    canRetry={state.canRetry} needsReentry={state.needsReentry} journalKind={state.journal?.kind ?? null}
    form={form} review={review} proposed={proposed} cancelReasonRequired={reasonRequired}
    onBack={back} onRefresh={() => run('refresh')} onOpenForm={openForm} onEdit={edit} onPrepareForm={prepareForm}
    onCloseForm={closeForm}
    onPrepare={command => prepare(command)} onSend={() => { void send(); }}
    onCloseReview={closeReview}
    onRetry={() => run('retry')} onAcknowledge={() => { void showAgreement(); }} />;
}
