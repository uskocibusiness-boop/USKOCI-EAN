import { useCallback, useInsertionEffect, useRef, useState } from 'react';
import { useFocusEffect } from 'expo-router';
import { StyleSheet, View } from 'react-native';
import { applicationServiceAccountCurrent, applicationServiceClientService,
  type ApplicationServiceIntent, type ApplicationServiceResult, type ApplicationServiceMode, type ApplicationServiceCapacity } from '../../data/applicationServiceClientService';
import { T } from '../Text';
import { Section } from '../system/Section';
import { V2Action } from '../v2/V2Action';
import { applicationServiceOfferV2Built } from '../../data/applicationServiceOfferGate';

/** One opt-in for the service of the submitted application. Preparing the signed
 * document is internal; reopening/checking never restores consent or retries Save. */
type ApplicationServiceOfferProps = {
  input: ApplicationServiceIntent; openProfile: () => void; receiptOnly?: boolean; onDismiss?: () => void;
  openConversation?: (service: string) => void; suggestedService?: string;
};
type ApplicationServiceLease = {
  input: ApplicationServiceIntent; focused: boolean; generation: number; busy: boolean;
  checkOnIdle: boolean; dismissed: boolean;
  offerKey: string | null; cancelWait: (() => void) | null;
};

export function ApplicationServiceOffer(props: ApplicationServiceOfferProps) {
  const { accountId, accountRevision, applicationId, applicationVersion, needId, profileId } = props.input;
  // The mounted view, not just asynchronous callbacks, belongs to this exact
  // application/account incarnation. A pending new read must never display
  // the previous owner's service, consent, error or confirmation.
  return <OwnedApplicationServiceOffer key={JSON.stringify([accountId, accountRevision, applicationId, applicationVersion, needId, profileId])} {...props} />;
}

function OwnedApplicationServiceOffer({ input, openProfile, openConversation, suggestedService, receiptOnly = false, onDismiss }: ApplicationServiceOfferProps) {
  // The keyed parent remounts for each application/account identity. Only async
  // leases live in this ref; everything the render draws is React state.
  const lease = useRef<ApplicationServiceLease>({ input: { ...input }, focused: false, generation: 0, busy: false,
    checkOnIdle: false, dismissed: false, offerKey: null, cancelWait: null });
  const [value, setValue] = useState<ApplicationServiceResult | null>(null);
  const [busy, setBusy] = useState(false);
  const [uncertain, setUncertain] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [alreadyPresent, setAlreadyPresent] = useState(false);
  const [needsProfile, setNeedsProfile] = useState<string | null>(null);
  const [selection, setSelection] = useState<readonly ApplicationServiceMode[] | null>(null);
  const [capacitySelection, setCapacitySelection] = useState<{ capacity: ApplicationServiceCapacity; revision: number } | null>(null);
  const [explicitAddition, setExplicitAddition] = useState(false);
  const [dismissed, setDismissed] = useState(false);
  const [focusGeneration, setFocusGeneration] = useState(0);
  const mounted = useRef(false);
  const current = (generation: number) => mounted.current && lease.current.focused && lease.current.generation === generation
    && applicationServiceAccountCurrent(lease.current.input);
  // Native press callbacks can outlive a refetch of the same application. A
  // new offer or focus must not accept a click tied to the previous rendering.
  const generationAtRender = focusGeneration;
  const presentation = {};
  const committedPresentation = useRef<object | null>(null);
  useInsertionEffect(() => {
    committedPresentation.current = presentation;
    return () => { if (committedPresentation.current === presentation) committedPresentation.current = null; };
  }, [presentation]);
  const fromPresentation = () => committedPresentation.current === presentation && current(generationAtRender)
    && !lease.current.busy && !lease.current.dismissed;

  const offer = value?.state==='NONE' ? value.offer : undefined;
  const preparedModes = value && value.state!=='NONE' ? value.selectedModes : undefined;
  const identity = offer ?? (value && value.state!=='NONE' ? value : undefined);
  const conversationService = identity?.service ?? (typeof suggestedService==='string' ? suggestedService.trim() : '');
  const options = offer?.modes ?? preparedModes;
  // A recovered signed review is the displayed choice. A local selection from
  // an earlier unsigned offer must never override its modes on the next click.
  const selected = preparedModes ?? (selection && options && selection.every(mode=>options.includes(mode)) ? selection
    : options?.length===1 ? options : null);
  const capacity = offer ? offer.providerCapacity ?? (capacitySelection?.revision===offer.capacityRevision ? capacitySelection.capacity : null) : value && value.state!=='NONE' ? value.declaration?.capacity : null;
  const capacityRevision = offer?.capacityRevision ?? (value && value.state!=='NONE' ? value.declaration?.previousRevision : undefined);
  const declaration = capacity && capacityRevision!==undefined ? {capacity,previousRevision:capacityRevision} : undefined;
  const act = async (add: boolean) => {
    const owner = lease.current;
    const generation = owner.generation;
    if (!current(generation) || (receiptOnly && owner.dismissed)) return;
    // A fast blur/focus can happen before an old read or Save settles. Queue one
    // read-only check, but never release the real in-flight writer or replay consent.
    if (owner.busy) { if (!add) owner.checkOnIdle = true; return; }
    // Presentation only: a later read-only check can still confirm this click.
    // It never grants permission to prepare or save again.
    if (add && (!identity || !selected || !declaration)) return;
    if (add) setExplicitAddition(true);
    owner.checkOnIdle = false;
    owner.busy = true; setBusy(true); setUncertain(true); setError(null);
    try {
      let result = await applicationServiceClientService.read(owner.input, add, add ? selected ?? undefined : undefined, add ? declaration : undefined, add ? identity : undefined);
      if (!current(generation)) return;
      // This click authorizes only the known service of this owned application.
      // The server prepares it without AI; there is no second user confirmation.
      if (add && result.ok && result.podatak.state === 'READY') {
        const saved = await applicationServiceClientService.save(owner.input, result.podatak);
        if (!current(generation)) return;
        if (!saved.ok) { setValue(null); setAlreadyPresent(false); setError(saved.poruka); return; }
        result = await applicationServiceClientService.read(owner.input);
      }
      // Observe the existing background binder briefly. These reads cannot save,
      // submit another application or repeat a model request after a lost reply.
      for (let attempt = 0; attempt < 4 && result.ok && result.podatak.state === 'SAVED'; attempt++) {
        if (!current(generation)) return;
        await new Promise<void>(resolve => {
          const finish = () => {
            clearTimeout(timer);
            if (owner.cancelWait === finish) owner.cancelWait = null;
            resolve();
          };
          const timer = setTimeout(finish, 1200);
          owner.cancelWait = finish;
        });
        if (!current(generation)) return;
        result = await applicationServiceClientService.read(owner.input);
      }
      if (!current(generation)) return;
      if (result.ok) {
        const freshOffer = result.podatak.state==='NONE' ? result.podatak.offer : undefined;
        if (freshOffer) {
          const offerKey = JSON.stringify([freshOffer.categoryId, freshOffer.service, freshOffer.modes, freshOffer.providerCapacity, freshOffer.capacityRevision]);
          if (owner.offerKey !== offerKey) {
            setSelection(null); setCapacitySelection(null);
            owner.offerKey = offerKey;
          }
        }
        setValue(result.podatak); setAlreadyPresent(false); setNeedsProfile(null); setUncertain(false);
      }
      else if (result.kod === 'APPLICATION_SERVICE_ALREADY_PRESENT') {
        setValue(null); setAlreadyPresent(true); setNeedsProfile(null); setUncertain(false);
      } else {
        setValue(null); setError(result.poruka); setAlreadyPresent(false); setUncertain(true);
        setNeedsProfile(['APPLICATION_SERVICE_PROFILE_DRAFT_OPEN', 'APPLICATION_SERVICE_DRAFT_CHANGED',
          'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED', 'APPLICATION_SERVICE_AREA_REQUIRED',
          'APPLICATION_SERVICE_LIMIT', 'APPLICATION_SERVICE_TASK_CHANGED', 'WORKER_PROFILE_RESTRICTED'].includes(result.kod)
          ? result.kod : null);
      }
    } catch {
      if (current(generation)) { setValue(null); setAlreadyPresent(false); setError('Trenutno ne možemo da potvrdimo dodavanje. Pokušajte ponovo.'); setUncertain(true); }
    } finally {
      owner.busy = false;
      if (current(owner.generation)) {
        if (owner.checkOnIdle) { owner.checkOnIdle = false; void act(false); }
        else setBusy(false);
      }
    }
  };
  useFocusEffect(useCallback(() => {
    const owner = lease.current;
    mounted.current = true; owner.focused = true; owner.generation++;
    setFocusGeneration(owner.generation);
    setUncertain(true);
    // The same response ID locates a prepared/saved result after cold start.
    void act(false);
    return () => {
      owner.focused = false; owner.generation++; mounted.current = false;
      owner.checkOnIdle = false;
      // Clearing a timer alone strands its awaited Promise and owner.busy forever.
      // Settle the local wait after invalidating this focus; it cannot send a write.
      owner.cancelWait?.();
    };
    // The keyed component's lease, not a render or state update, opens this read.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []));

  const prepared = value && value.state !== 'NONE' ? value : null;
  const confirmed = !uncertain && (alreadyPresent || prepared?.state === 'CONFIRMED');
  const saved = prepared?.state === 'SAVED';
  const changed = !uncertain && prepared?.state === 'CHANGED';
  const profileHelp = !!needsProfile || changed;
  const conversationAvailable = !!openConversation && !!conversationService && !confirmed && !saved && !profileHelp && !explicitAddition;
  // A known profile/task change has an existing way forward even when this
  // optional card was opened by the receipt's passive read, before any Add click.
  if (receiptOnly && (dismissed || (!explicitAddition && !profileHelp && (confirmed || (uncertain && !conversationAvailable)
    || (value?.state !== 'NONE' && !conversationAvailable && !(preparedModes && value?.state==='READY')))))) return null;
  if (!uncertain && alreadyPresent && !explicitAddition) return null;
  return <Section>
    <View style={styles.body} testID="application-service-offer">
      <T variant="bodyStrong" accessibilityLiveRegion="polite">{confirmed
        ? alreadyPresent ? 'Ova usluga je već u Vašem profilu.' : 'Dodato u radni profil.'
        : saved && !uncertain ? 'Dodavanje je u toku.' : busy ? 'Proveravamo mogućnost dodavanja usluge.'
          : profileHelp ? 'Dopunu možete nastaviti u radnom profilu.'
          : uncertain ? conversationAvailable
            ? 'Trenutno ne možemo da proverimo direktno dodavanje. Možete nastaviti u JA MOGU.'
            : 'Proverite stanje dodavanja usluge.'
            : identity ? 'Želite li da dodate uslugu '+identity.service+' u radni profil?' : 'Dodajte ovu vrstu zadatka u radni profil.'}</T>
      {offer && !confirmed && !profileHelp ? <>
        <T variant="body">Kako pružate ovu uslugu?</T>
        {options?.length===1 ? <T variant="meta">{options[0]==='REMOTE'?'Na daljinu':'Na licu mesta'}</T>
          : <View style={styles.body}>{([['Na licu mesta',['ON_SITE']],['Na daljinu',['REMOTE']],['Na oba načina',['ON_SITE','REMOTE']]] as const).map(([label,modes])=><V2Action
            key={label} compact kind={JSON.stringify(selected)===JSON.stringify(modes)?'primary':'quiet'} label={label} disabled={busy||uncertain}
            onPress={()=>{if(fromPresentation()&&!uncertain) setSelection(modes);}}/>)}</View>}
        {offer.providerCapacity ? <T variant="meta">Svojstvo pružaoca: {offer.providerCapacity==='PRIVATE'?'Privatno lice':'Trgovac'}</T> : <>
          <T variant="body">U kom svojstvu pružate ovu uslugu?</T>
          {([['Kao privatno lice','PRIVATE'],['Kao trgovac','BUSINESS']] as const).map(([label,choice])=><V2Action key={choice} compact kind={capacity===choice?'primary':'quiet'} label={label} disabled={busy||uncertain}
            onPress={()=>{if(fromPresentation()&&!uncertain) setCapacitySelection({ capacity: choice, revision: offer.capacityRevision });}}/>)}
        </>}
      </> : null}
      {preparedModes && !offer && !confirmed ? <T variant="meta">Način rada: {preparedModes.length===2?'Na oba načina':preparedModes[0]==='REMOTE'?'Na daljinu':'Na licu mesta'}</T> : null}
      {preparedModes && !offer && !confirmed && capacity ? <T variant="meta">Svojstvo pružaoca: {capacity==='PRIVATE'?'Privatno lice':'Trgovac'}</T> : null}
      {!confirmed && !profileHelp ? <V2Action compact loading={busy} error={error} disabled={busy||(!uncertain&&!saved&&(!identity||!selected||!declaration))}
        label={error ? 'Pokušajte ponovo' : saved ? 'Osvežite' : receiptOnly ? 'Dodajte uslugu u radni profil' : 'Dodajte'}
        onPress={() => { if (fromPresentation()) void act(!uncertain && !saved); }} /> : null}
      {conversationAvailable ?
        <V2Action compact kind="quiet" label="Dopunite u razgovoru" disabled={busy} onPress={() => {
          if (!fromPresentation()) return;
          lease.current.dismissed = true;
          setDismissed(true);
          openConversation?.(conversationService);
        }} /> : null}
      {profileHelp ? <V2Action compact kind="quiet" label="Otvorite radni profil" error={error ?? 'Profil je u međuvremenu izmenjen.'} onPress={() => {
        if (fromPresentation()) openProfile();
      }} disabled={busy} /> : null}
      {receiptOnly && !busy ? <V2Action compact kind="quiet" label={confirmed?'U redu':'Ne sada'} onPress={() => { if (fromPresentation()) { lease.current.dismissed = true; setDismissed(true); onDismiss?.(); } }} /> : null}
    </View>
  </Section>;
}
const styles = StyleSheet.create({ body: { gap: 12 } });

/**
 * WI-23 phase A (O-01, O-11). After a successful manual application the worker is always offered to add the service to
 * JA MOGU. In builds without the signed direct-offer contract, nothing is read or written here: the action opens
 * the existing JA MOGU conversation with the service as an editable suggestion; nothing is sent until the person sends it.
 */
export function ApplicationServiceSuggestion({ input, service, openConversation, onDismiss }: {
  input: ApplicationServiceIntent; service: string; openConversation: (service: string) => void; onDismiss?: () => void;
}) {
  const [dismissed, setDismissed] = useState(false);
  const live = useRef(false), consumed = useRef(false);
  useInsertionEffect(() => {
    live.current = true;
    return () => { live.current = false; };
  }, []);
  const take = () => {
    if (!live.current || consumed.current || !applicationServiceAccountCurrent(input)) return false;
    consumed.current = true; setDismissed(true);
    return true;
  };
  if (dismissed) return null;
  const name = service.trim();
  return <Section>
    <View style={styles.body} testID="application-service-suggestion">
      <T variant="bodyStrong" accessibilityLiveRegion="polite">Usluga nije dodata. Možete je dodati u JA MOGU.</T>
      {name ? <T variant="meta">{name}</T> : null}
      <V2Action compact label="Dodajte ovu uslugu u JA MOGU"
        onPress={() => { if (take()) openConversation(name); }} />
      <V2Action compact kind="quiet" label="Ne sada" onPress={() => { if (take()) onDismiss?.(); }} />
    </View>
  </Section>;
}

/** The receipt entry: the signed v2 offer only in a build whose server contract is approved; otherwise the suggestion. */
export function ApplicationReceiptServiceOffer({ service, openConversation, ...props }: Parameters<typeof ApplicationServiceOffer>[0] & {
  service: string; openConversation: (service: string) => void;
}) {
  return applicationServiceOfferV2Built() ? <ApplicationServiceOffer {...props} openConversation={openConversation} suggestedService={service} />
    : <ApplicationServiceSuggestion key={JSON.stringify([props.input.accountId, props.input.accountRevision, props.input.applicationId,
      props.input.applicationVersion, props.input.needId, props.input.profileId, service])}
      input={props.input} service={service} openConversation={openConversation} onDismiss={props.onDismiss} />;
}
