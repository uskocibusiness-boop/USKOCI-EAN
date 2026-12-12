import { useCallback, useRef, useState } from 'react';
import { AppState } from 'react-native';
import { router, useFocusEffect } from 'expo-router';
import type { JavniProfilProjekcija, RadnikProfilProjekcija } from '../../contracts/projections';
import { sesijaSada, useSesija } from '../../store/sesija';
import { useIzvor } from '../../store/uloga';
import { ownProfileClientService, type OwnProfileIdentity } from '../../data/ownProfileClientService';
import { publicProfileClientService } from '../../data/publicProfileClientService';
import { authClientService } from '../../data/authClientService';
import { useFocusedResource } from '../../hooks/useFocusedResource';
import { useWorkerExecutionModes } from '../../hooks/useWorkerExecutionModes';
import { AccountReputation } from '../../ui/reviews/AccountReputation';
import { ProfilePhoto } from '../../ui/media/ContextPhotos';
import { ProfileWorkSummary } from '../../ui/profile/ProfileWorkSummary';
import { ownPreviewPhoto } from '../../ui/profile/ownPreviewPhoto';
import { cityLabel } from '../../ui/profile/cityLabel';
import { workProfileSummary } from '../../ui/profile/workProfileSummary';
import { Avatar } from '../../ui/system/Avatar';
import { PublicProfileSheet, type PublicProfileState } from '../../ui/system/PublicProfileSheet';
import { useConfirmSheet } from '../../ui/system/ConfirmSheet';
import { inicijali } from '../../lib/inicijali';
import { PROFILE_AVATAR, ProfileHub, type ProfileHubIdentity, type ProfileHubPath } from '../../ui/profile/ProfileHubPresentation';
import { attempt, settle } from '../../lib/settle';

type ActionScope = { accountId: string; accountRevision: number; busy: boolean };
/** The work profile's saved skills and territory, as read by the profile screen. */
type WorkCapability = OwnProfileIdentity & Pick<RadnikProfilProjekcija, 'vestine' | 'workAreas'>;

/** The visit's own busy flag lives on its scope object, which handlers share; set outside render (WI-40). */
function markBusy(scope: ActionScope, busy: boolean) { scope.busy = busy; }

export default function Profil() {
  const { user, accountRevision } = useSesija();
  const accountId = user?.id;
  const izvor = useIzvor();
  // One account has one identity and, beside it, how it can help (owner decision 1, 2026-09-19).
  // The hub used to be two hubs chosen by a global mode, with a switch between them. It now reads
  // both of the account's own profile rows: the one tasks are published under carries the name and
  // the photo, the other says whether tasks can be offered to this person at all. The work profile is
  // read by its own projection (the one the work profile screen reads), because its one line on the hub
  // names its skills and area as well as its state (owner's phone, 8 Oct 2026).
  // A successfully absent optional profile is a verified snapshot too. Wrapping it
  // keeps null separate from the resource's "not read yet" marker on a re-read.
  const loadIdentity = useCallback(async () => ({ identity: await ownProfileClientService.read(accountId ?? '', 'narucilac') }), [accountId]);
  const loadCapability = useCallback(async (): Promise<{ capability: WorkCapability | null }> => {
    const worker = await izvor.mojRadnikProfil();
    const capability: WorkCapability | null = worker ? { accountId: accountId ?? '', profileId: worker.id, kind: 'WORKER', ime: worker.ime.trim() || null,
      grad: worker.grad.trim() || null, stanje: worker.stanje, vestine: worker.vestine, workAreas: worker.workAreas } : null;
    return { capability };
  }, [accountId, izvor]);
  const requesterRead = useFocusedResource(loadIdentity, { retainOnRefresh: true, coalesce: true });
  const capabilityRead = useFocusedResource(loadCapability, { retainOnRefresh: true, coalesce: true });
  const executionModes = useWorkerExecutionModes(capabilityRead.data?.capability?.profileId ?? null);
  const actionScope = useRef<ActionScope | null>(null);
  const logoutQuestion = useRef<ActionScope | null>(null);
  const [renderedScope, setRenderedScope] = useState<ActionScope | null>(null);
  const [busy, setBusy] = useState(false);
  const [logoutError, setLogoutError] = useState(false);
  const confirmation = useConfirmSheet(), retireConfirmation = confirmation.close;
  // "Kako te drugi vide" (Airbnb's standard): the person's own public profile, as a sheet over this screen. Opened only by an explicit
  // press and retired with the focus and the account, like every sheet of a read that can arrive late.
  const [publicState, setPublicState] = useState<{ scope: ActionScope; view: PublicProfileState } | null>(null);
  const publicRequest = useRef(0);
  const publicReadAbort = useRef<AbortController | null>(null);
  const publicView = publicState?.scope === renderedScope && renderedScope?.accountId === accountId &&
    renderedScope.accountRevision === accountRevision ? publicState.view : null;
  const closePublicProfile = useCallback(() => {
    publicRequest.current++; publicReadAbort.current?.abort(); publicReadAbort.current = null; setPublicState(null);
  }, []);

  useFocusEffect(useCallback(() => {
    const scope: ActionScope | null = accountId ? { accountId, accountRevision, busy: false } : null;
    actionScope.current = scope;
    setRenderedScope(scope);
    setBusy(false);
    setLogoutError(false);
    const subscription = AppState.addEventListener('change', next => {
      // The independently loaded sheet follows the same foreground boundary as
      // profile resources; it must not remain above their cleared private data.
      if (next !== 'active') closePublicProfile();
    });
    return () => { if (actionScope.current === scope) actionScope.current = null;
      if (logoutQuestion.current === scope) logoutQuestion.current = null;
      subscription.remove(); retireConfirmation(); closePublicProfile(); };
  }, [accountId, accountRevision, retireConfirmation, closePublicProfile]));

  function isCurrent(scope: ActionScope) {
    return actionScope.current === scope && sesijaSada().user?.id === scope.accountId &&
      sesijaSada().accountRevision === scope.accountRevision;
  }

  function beginAction() {
    // A retained callback belongs to the visit that rendered it, never a later account or focus.
    const scope = renderedScope;
    if (!scope || scope.busy || logoutQuestion.current || !isCurrent(scope)) return null;
    markBusy(scope, true);
    setBusy(true);
    return scope;
  }

  function navigate(action: () => void) {
    if (!beginAction()) return;
    action();
  }

  async function logout() {
    const scope = beginAction(); if (!scope) return;
    setLogoutError(false);
    await settle(async () => {
      const out = await attempt(() => authClientService.signOutLocal({ accountId: scope.accountId, accountRevision: scope.accountRevision }));
      if (out.threw && isCurrent(scope)) setLogoutError(true);
    }, () => { if (isCurrent(scope)) { markBusy(scope, false); setBusy(false); } });
  }

  function askLogout() {
    const scope = renderedScope;
    if (!scope || scope.busy || logoutQuestion.current || !isCurrent(scope)) return;
    logoutQuestion.current = scope;
    confirmation.ask({ title: 'Odjaviti se?',
      message: 'Ako se odjavite, neposlate poruke u Dogovorima i lokalni glasovni snimci možda više neće biti dostupni na ovom uređaju.',
      confirmLabel: 'Odjavite se', cancelLabel: 'Ostanite prijavljeni', tone: 'danger',
      onCancel: () => { if (logoutQuestion.current === scope) logoutQuestion.current = null; },
      onConfirm: () => { if (logoutQuestion.current !== scope || !isCurrent(scope)) return;
        logoutQuestion.current = null; return logout(); },
    });
  }

  function retryRead(refresh: () => Promise<void>) {
    const scope = renderedScope;
    if (!scope || scope.busy || logoutQuestion.current || !isCurrent(scope)) return;
    void refresh();
  }

  const requesterMissing = !requesterRead.loading && !requesterRead.error && requesterRead.data?.identity === null;
  const identity: OwnProfileIdentity | null = requesterRead.data?.identity ??
    (requesterMissing && !capabilityRead.loading && !capabilityRead.error ? capabilityRead.data?.capability ?? null : null);
  const capability = capabilityRead.loading || capabilityRead.error ? null : capabilityRead.data?.capability ?? null;
  // Most accounts have a requester row. If that row is genuinely absent, wait for the work row
  // before deciding whether a fallback identity exists. A failed optional work read is never "no profile".
  const identityLoading = requesterRead.loading || (requesterMissing && capabilityRead.loading);
  const identityError = requesterRead.error || (requesterMissing && capabilityRead.error);
  const retryIdentity = requesterRead.error ? requesterRead.refresh : capabilityRead.refresh;
  const capabilityDetail = capabilityRead.loading ? 'Učitavamo radni profil…'
    : capabilityRead.error ? 'Radni profil trenutno nije dostupan.'
      : workProfileSummary(capability, executionModes.view);
  const photoReady = !!identity?.profileId && !identityLoading && !identityError;
  const openPhoto = () => { const id = identity?.profileId; if (!id || identityLoading || identityError) return;
    navigate(() => router.push({ pathname: '/profil/fotografija', params: { profileId: id } })); };
  // Sentences that mean something lead to the place (T4a, 2026-10-07): the rating line to "Ocene", "Završeni Dogovori" to the
  // Dogovori, on the section that holds the finished ones ("istorija"; the Dogovori screen takes it as `odeljak`).
  const openRatings = () => navigate(() => router.navigate('/profil/ocene'));
  const openFinished = () => navigate(() => router.navigate({ pathname: '/dogovori', params: { odeljak: 'istorija' } }));
  // The one Avatar at its header size, with the one way to take letters from a name; no name draws a person.
  const avatar = <Avatar initials={inicijali(identity?.ime)} size={PROFILE_AVATAR} />;
  // A city is shown as a city is written: typed as "NovI SAD" or "Novi sad" it reads "Novi Sad" here. Display only; the profile keeps what was typed.
  const city = identity?.grad?.trim() || capability?.grad?.trim();
  // Others read the person as the one who helps (the work profile) once it is active, and as the one who asks otherwise.
  const publicProfileId = (capability?.stanje === 'ACTIVE' ? capability.profileId : null) ?? identity?.profileId ?? null;
  function openPublicProfile() {
    const scope = renderedScope, profileId = publicProfileId;
    if (!scope || scope.busy || logoutQuestion.current || !isCurrent(scope) || !profileId || publicReadAbort.current || publicView?.loading || publicView?.refreshing) return;
    const request = ++publicRequest.current;
    const controller = new AbortController(); publicReadAbort.current = controller;
    const retained = publicView?.data?.profilId === profileId ? publicView.data : null;
    setPublicState({ scope, view: retained ? { loading: false, refreshing: true, data: retained } : { loading: true, data: null } });
    const settle = (data: JavniProfilProjekcija | null, notFound = false, refreshError = false) => {
      if (request === publicRequest.current && isCurrent(scope)) {
        publicReadAbort.current = null;
        setPublicState({ scope, view: { loading: false, data,
          ...(notFound ? { notFound: true } : {}), ...(refreshError ? { refreshError: true } : {}) } });
      }
    };
    void publicProfileClientService.javniProfil(profileId, controller.signal)
      .then(value => settle(value?.profilId === profileId ? value : null, value === null)).catch(() => settle(retained, false, !!retained));
  }
  const identityReady = !identityLoading && !identityError;
  const hubIdentity: ProfileHubIdentity = identityLoading ? { state: 'loading' }
    : identityError ? { state: 'error', retry: () => retryRead(retryIdentity) }
      : { state: 'ready', name: identity?.ime || null,
        refreshError: !!requesterRead.refreshError || (requesterMissing && !!capabilityRead.refreshError),
        refreshing: requesterRead.refreshing || (requesterMissing && capabilityRead.refreshing),
        onRefresh: () => retryRead(requesterRead.refreshError || !requesterMissing ? requesterRead.refresh : capabilityRead.refresh),
        // The place under the name is the one the account really has: the requester row's city, or else the work area's.
        // Nothing in the app sets the requester's city, so "Grad još nije unet" invited an action that did not exist.
        place: city ? cityLabel(city) : null,
        photo: identity?.profileId ? <ProfilePhoto profileId={identity.profileId} size={PROFILE_AVATAR} fallback={avatar} own /> : avatar,
        // The rating line is a way in: it opens "Ocene" (what the person received and gave, and with D12 the comments about them).
        photoReady, openPhoto, reputation: accountId
          ? <AccountReputation accountId={accountId} onOpen={openRatings} /> : null };

  // Something waits for the person when the work profile is not set up or is still a draft: the row says so with its dot (and says nothing while it reads).
  const capabilityNeedsAttention = !capabilityRead.loading && !capabilityRead.error && (!capability || capability.stanje === 'DRAFT');
  return <><ProfileHub identity={hubIdentity} capabilityDetail={capabilityDetail} capabilityNeedsAttention={capabilityNeedsAttention}
    capabilityError={capabilityRead.error || !!capabilityRead.refreshError} capabilityRefreshError={!!capabilityRead.refreshError}
    onRetryCapability={() => retryRead(capabilityRead.refresh)}
    busy={busy} email={user?.email} logoutError={logoutError} onLogout={askLogout}
    workSummary={identityReady ? <ProfileWorkSummary
      requesterProfileId={identity?.kind === 'REQUESTER' ? identity.profileId : null}
      workerProfileId={capability?.profileId ?? null} onOpen={openFinished} /> : undefined}
    onViewPublic={identityReady && publicProfileId ? openPublicProfile : undefined}
    sheet={publicView ? <PublicProfileSheet state={publicView} onClose={closePublicProfile} onRetry={openPublicProfile}
      photo={ownPreviewPhoto(publicView.data?.profilId, identity?.ime)} /> : undefined}
    open={(path: ProfileHubPath) => navigate(() => router.navigate(path))}
    onBack={() => navigate(() => router.canGoBack() ? router.back() : router.replace('/'))} />{confirmation.sheet}</>;
}
