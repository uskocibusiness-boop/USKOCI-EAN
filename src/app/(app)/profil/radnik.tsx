import { useCallback, useEffect, useRef, useState } from 'react';
import { useSyncRef } from '../../../hooks/useSyncRef';
import { AppState, View, type NativeScrollEvent, type NativeSyntheticEvent, type ScrollViewInstance } from 'react-native';
import { router, useFocusEffect, useLocalSearchParams } from 'expo-router';
import type { RadnikProfilProjekcija } from '../../../contracts/projections';
import { decodeWorkerAreas } from '../../../contracts/workerAreas';
import type { Ishod } from '../../../data/ports';
import { useOwnedEditor } from '../../../hooks/useOwnedEditor';
import { useWorkerExecutionModes } from '../../../hooks/useWorkerExecutionModes';
import { sesijaSada, useSesija } from '../../../store/sesija';
import { useIzvor } from '../../../store/uloga';
import { inicijali } from '../../../lib/inicijali';
import { noviUuidZahtevId } from '../../../lib/idempotencija';
import { ProfilePhoto } from '../../../ui/media/ContextPhotos';
import { RatingLine } from '../../../ui/profile/RatingLine';
import { useAccountName } from '../../../ui/profile/useAccountName';
import { HeaderInfo } from '../../../ui/settings/InfoTitle';
import { Avatar } from '../../../ui/system/Avatar';
import { brandAction } from '../../../ui/system/tokens';
import { V2Action } from '../../../ui/v2/V2Action';
import { WorkerProfileFooter, WorkerProfileForm, WorkerProfileFrame, WorkerProfileStatus, type WorkerNavigation } from '../../../ui/workerProfile/WorkerProfilePresentation';
import { workerProfileView } from '../../../ui/workerProfile/workerProfileDraft';
import { workerProfileInfoLines } from '../../../ui/workerProfile/workerProfileFacts';
import { rememberAiCorrection, rememberServiceRemoval } from '../../../data/aiCorrectionIntent';
import type { WorkerAiPart } from '../../../ui/workerProfile/workerProfileFacts';

type Snapshot = { profile: RadnikProfilProjekcija | null; read: number };
const failed = (): Ishod<Snapshot> => ({ ok: false, kod: 'PROFILE_READ_FAILED',
  poruka: 'Profil nije učitan. Proverite vezu pa pokušajte ponovo.' });
async function bounded<T>(request: () => Promise<T>, milliseconds: number): Promise<T> {
  let timer: ReturnType<typeof setTimeout> | undefined;
  try { return await Promise.race([request(), new Promise<never>((_, reject) => { timer = setTimeout(() => reject(new Error('PROFILE_TIMEOUT')), milliseconds); })]); }
  finally { if (timer !== undefined) clearTimeout(timer); }
}
export default function ProfilRadnikEkran() {
  const session = useSesija();
  return <OwnedWorkerProfile key={`${session.user?.id}:${session.accountRevision}`}
    accountId={session.user?.id} accountRevision={session.accountRevision} />;
}
function OwnedWorkerProfile({ accountId, accountRevision }: { accountId?: string; accountRevision: number }) {
  const izvor = useIzvor();
  // ONE NAME (owner, 8 Oct 2026): the work profile has no field for it. It takes the ACCOUNT's name, changed only in "Lični podaci".
  const account = useAccountName();
  const accountName = account.state === 'ready' ? account.name : null;
  const owns = useCallback(() => !!accountId && sesijaSada().user?.id === accountId &&
    sesijaSada().accountRevision === accountRevision, [accountId, accountRevision]);
  const [initialLife] = useState(() => ({ focus: null as object | null, active: !AppState.currentState || AppState.currentState === 'active', generation: 0 }));
  const lifecycle = useRef({ ...initialLife });
  // The lifecycle as drawn (WI-40): a copy published after every change of the ref, so the render reads state and the
  // handlers it made compare the live ref with the focus and generation they were drawn with.
  const [life, setLife] = useState(initialLife);
  const [foreground, setForeground] = useState(initialLife.active), [resumeRequired, setResumeRequired] = useState(false);
  const [focusEpoch, setFocusEpoch] = useState(0);
  const scroll = useRef<ScrollViewInstance>(null), readingOffset = useRef(0);
  const returningTo = useRef<{ y: number; fromFocus: object | null } | null>(null);
  useFocusEffect(useCallback(() => {
    const token = {}; lifecycle.current.focus = token; setLife({ ...lifecycle.current }); setFocusEpoch(value => value + 1);
    return () => { if (lifecycle.current.focus === token) { lifecycle.current.focus = null; lifecycle.current.generation++; setLife({ ...lifecycle.current }); } };
  }, []));
  useEffect(() => {
    const lifecycleNow = lifecycle;
    const subscription = AppState.addEventListener('change', state => {
    const active = state === 'active';
    if (lifecycle.current.active === active) return;
    lifecycle.current.active = active; lifecycle.current.generation++; setLife({ ...lifecycle.current });
    setForeground(lifecycle.current.active); setResumeRequired(true);
  }); return () => { subscription.remove(); lifecycleNow.current.active = false; }; }, []);
  const readSequence = useRef(0);
  const read = useCallback(async (): Promise<Ishod<Snapshot>> => {
    if (!owns()) return failed();
    const sequence = ++readSequence.current;
    try {
      const profile = await bounded(() => izvor.mojRadnikProfil(), 15_000);
      if (!owns()) return failed();
      return { ok: true, podatak: { profile, read: sequence } };
    } catch { return { ok: false, kod: 'PROFILE_READ_FAILED', poruka: 'Profil nije učitan. Proverite vezu pa pokušajte ponovo.' }; }
  }, [izvor, owns]);
  const editor = useOwnedEditor(read);
  const executionModes = useWorkerExecutionModes(editor.data?.profile?.id ?? null, editor.data?.read ?? 0);
  const latestModes = useRef(executionModes.view);
  useSyncRef(latestModes, executionModes.view);
  const latestStatus = useRef(editor.data?.profile?.stanje);
  useSyncRef(latestStatus, editor.data?.profile?.stanje);
  // This route only reads the authoritative profile. Every change is owned by
  // the separate signed JA MOGU conversation, never by a hidden manual form.
  const params = useLocalSearchParams<{ uredi?: string; n?: string }>(), openedFor = useRef<string | null>(null);
  useEffect(() => {
    if (!foreground || !resumeRequired || !lifecycle.current.focus) return;
    let current = true;
    const generation = lifecycle.current.generation;
    void editor.refresh().then(() => {
      if (current && owns() && lifecycle.current.active && generation === lifecycle.current.generation) setResumeRequired(false);
    });
    return () => { current = false; };
  // eslint-disable-next-line react-hooks/exhaustive-deps -- reads the latest values at run time; re-runs only on the listed fields
  }, [foreground, resumeRequired, editor.refresh, focusEpoch, owns]);
  const focus = life.focus, generation = life.generation;
  const current = () => owns() && !!focus && lifecycle.current.focus === focus && lifecycle.current.active && lifecycle.current.generation === generation;
  const enabled = owns() && !!focus && life.active && !resumeRequired && !editor.loading && !editor.error;
  const back = () => {
    if (!current()) return;
    returningTo.current = null;
    if (router.canGoBack()) router.back(); else router.replace('/profil');
  };
  const openConversation = (part?: WorkerAiPart, activation = false) => {
    if (!enabled || !current() || latestStatus.current === 'SUSPENDED') return;
    if(activation){
      router.navigate({pathname:'/profil/razgovor',params:{activationRequest:noviUuidZahtevId()}});
    }else if(part && accountId){
      const correction = rememberAiCorrection({accountId,accountRevision},`worker.${part}`);
      if(correction)router.navigate({pathname:'/profil/razgovor',params:{aiCorrection:correction.token}});
    }else router.navigate('/profil/razgovor');
  };
  // Owner, 17.12.2026: a service is removed through JA MOGU, so the description is aligned in the same review.
  const removeService = (service: string) => {
    if (!enabled || !current() || latestStatus.current === 'SUSPENDED' || !accountId) return;
    const removal = rememberServiceRemoval({ accountId, accountRevision }, service);
    if (removal) router.navigate({ pathname: '/profil/razgovor', params: { aiCorrection: removal.token } });
  };
  const refresh = () => { if (current()) void editor.refresh(); };
  const navigate = (path: WorkerNavigation, pointOnly = false) => {
    if (!enabled || !current()) return;
    if (latestStatus.current === 'SUSPENDED' && path === '/profil/lokacija') return;
    if (pointOnly && (latestModes.current.kind !== 'confirmed'
      || !latestModes.current.modes.includes('ON_SITE') || !editor.data?.profile)) return;
    // Capture before blur replaces the private form with a short status. Its
    // native scroll clamp must not overwrite where this owner was reading.
    returningTo.current = { y: readingOffset.current, fromFocus: focus };
    if (path === '/profil/lokacija' || path === '/profil/svojstvo') { openConversation(path === '/profil/lokacija' ? 'area' : 'skills'); return; }
    if (path === '/profil/obavestenja') router.navigate({ pathname: path, params: { skup: 'WORKER' } });
    else router.navigate(path);
  };
  const visible = foreground && !resumeRequired && !!editor.data && !!focus;
  const rememberReading = (event: NativeSyntheticEvent<NativeScrollEvent>) => {
    if (visible && current() && !returningTo.current) readingOffset.current = Math.max(0, event.nativeEvent.contentOffset.y);
  };
  const resumeReading = () => {
    const target = returningTo.current;
    if (!visible || !current() || !target || target.fromFocus === focus || !scroll.current) return;
    returningTo.current = null;
    // The form has laid out again; native scrollTo clamps if the updated
    // content is shorter. No timer can move the next route or another owner.
    scroll.current.scrollTo({ y: target.y, animated: false });
  };
  const beginReading = (event: NativeSyntheticEvent<NativeScrollEvent>) => {
    if (!visible || !current()) return;
    returningTo.current = null;
    rememberReading(event);
  };
  const profile = editor.data?.profile ?? null;
  const status = profile?.stanje ?? null;
  const firstSave = profile === null;
  const introOnly = firstSave;
  // Legacy personal-data links open the biography topic once per tap.
  useEffect(() => {
    const token = params.uredi === 'o-meni' && params.n ? params.n : null;
    if (!token || openedFor.current === token || profile === null || profile.stanje === 'SUSPENDED' || !enabled || !current()) return;
    openedFor.current = token;
    openConversation('identity');
  // eslint-disable-next-line react-hooks/exhaustive-deps -- reads the latest values at run time; re-runs only on the listed fields
  }, [params.uredi, params.n, profile, enabled]);
  const showFooter = (status !== 'ACTIVE' && status !== 'SUSPENDED') || editor.loading || !!editor.error;
  const value = workerProfileView(profile);
  // The account name is authoritative; the saved name is only a read fallback.
  const profileName = accountName?.trim() || value?.ime.trim() || '';
  const basicsReady = !!value && profileName.length >= 2 && value.vestine.length > 0;
  const savedAreasReady = (decodeWorkerAreas(value?.workAreas)?.length ?? 0) > 0;
  const remoteOnly = executionModes.view.kind === 'confirmed' && executionModes.view.modes.length > 0
    && executionModes.view.modes.every(mode => mode === 'REMOTE');
  // Display and signed-review entry follow the saved territory/modes. They do not
  // grant activation or relax the signed review requirements.
  const locationReady = savedAreasReady || remoteOnly;
  // Ordinary service facts can only be changed through the interview.
  // No entry of this screen activates the profile itself: activation is asked in the interview (WI-40 keeps this a plain value,
  // because the compiler cannot read a flag out of an object that also holds the handlers).
  const primaryActivates = false;
  const primary: { label: string; run: () => void } =
    status === 'SUSPENDED' ? { label: 'Proverite profil', run: refresh } :
    status === 'ACTIVE' ? { label: 'Uredite kroz razgovor', run: () => openConversation() } :
    { label: firstSave ? 'Započnite razgovor' : 'Nastavite kroz razgovor', run: () => openConversation(undefined, true) };
  // What the profile does with its data is behind the "ⓘ" in the bar, not a block of sentences on the screen (owner's phone, 8 Oct 2026).
  // The card "Kako te vide kad uskačeš": the face (the account's own photo, or its letters), and the rating when there is one.
  const accountProfileId = account.state === 'ready' ? account.profileId ?? null : null;
  const stand = <Avatar initials={inicijali(accountName ?? value?.ime ?? null)} size={56} />;
  const face = accountProfileId ? <ProfilePhoto profileId={accountProfileId} size={56} fallback={stand} own /> : stand;
  return <WorkerProfileFrame back={back} scrollRef={scroll} onScroll={rememberReading} onScrollBeginDrag={beginReading}
    right={visible ? <HeaderInfo title="Na šta utiče radni profil" testID="worker-profile-info" info={workerProfileInfoLines()} /> : undefined}
    footer={visible && showFooter ? <WorkerProfileFooter error={editor.error}>
      <V2Action label={primary.label} disabled={!enabled} onPress={primary.run} style={brandAction} />
    </WorkerProfileFooter> : undefined}>
    {!visible ? <WorkerProfileStatus loading={!foreground || resumeRequired || editor.loading} error={editor.error} retry={refresh} />
      : <View testID="worker-profile-reading" onLayout={resumeReading}><WorkerProfileForm draft={value} disabled={!enabled} status={status} navigate={navigate}
        checks={{ basics: basicsReady, area: locationReady }} readyToActivate={primaryActivates}
        openConversation={openConversation} onRemoveService={removeService} showConversationAction={status !== 'DRAFT'} profileExists={profile !== null} introOnly={introOnly}
        face={face} rating={accountId ? <RatingLine accountId={accountId} /> : undefined}
        executionModes={executionModes.view} refreshModes={executionModes.refresh}
        accountName={accountName} onUseAccountName={() => openConversation('identity')} /></View>}
  </WorkerProfileFrame>;
}
