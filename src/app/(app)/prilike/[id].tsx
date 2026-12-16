import { Share } from 'react-native';
import { PublicNeedPresentation } from '../../../ui/v2/PublicNeedPresentation';
import { taskShareMessage } from '../../../ui/v2/detail/taskShare';
import { useTaskFit } from '../../../ui/v2/detail/useTaskFit';
import { NeedPhotos, ProfilePhoto } from '../../../ui/media/ContextPhotos';
import { LocationMapPreview } from '../../../ui/location/LocationMapPreview';
import { TaskQaInline } from '../../../ui/qa/TaskQaInline';
import { useTaskQaInline } from '../../../ui/qa/useTaskQaInline';
import type { PublicProfileState } from '../../../ui/system/PublicProfileSheet';
import { Avatar } from '../../../ui/system/Avatar';
import { useSafetyEntry } from '../../../ui/safety/useSafetyEntry';
import { inicijali } from '../../../lib/inicijali';
import { useCallback, useEffect, useRef, useState } from 'react';
import { useFocusEffect, useLocalSearchParams, useRouter } from 'expo-router';
import { useIzvor } from '../../../store/uloga';
import type { TaskRelation } from '../../../data/taskRelation';
import { useSesija, sesijaSada } from '../../../store/sesija';
import { useFocusedResource } from '../../../hooks/useFocusedResource';
import { withDeadline } from '../../../lib/settle';

/** Retiring the focus also retires the timeout, even if a transport ignores cancellation. */
async function readDetailPart<T>(signal: AbortSignal, work: () => Promise<T>) {
  let retire: () => void;
  const canceled = new Promise<never>((_, reject) => { retire = () => reject(new Error('TASK_READ_RETIRED')); });
  signal.addEventListener('abort', retire!);
  try {
    return await withDeadline(() => Promise.race([work(), canceled]), 15_000, () => new Error('TASK_READ_TIMEOUT'));
  } finally { signal.removeEventListener('abort', retire!); }
}

type ActionScope = { id: string | null; accountId: string | undefined; accountRevision: number; busy: boolean; refreshing: boolean };

export default function PrilikaDetaljiEkran() {
  const params = useLocalSearchParams<{ id: string | string[] }>();
  const id = typeof params.id === 'string' && params.id.trim() ? params.id : null;
  const router = useRouter();
  const izvor = useIzvor();
  const { user, accountRevision } = useSesija();
  const accountId = user?.id;
  const readRequest = useRef(0);
  const load = useCallback(async (signal: AbortSignal) => {
    const request = ++readRequest.current;
    return { request, prilika: id ? await readDetailPart(signal, () => izvor.prilika(id)) : null };
  }, [id, izvor]);
  const resource = useFocusedResource(load, { retainOnRefresh: true });

  // Start beside the public task. Its title, price, map and questions can render while the
  // private read runs. Only the corresponding visit may enable an application or open a Dogovor.
  const loadRelation = useCallback(async (signal: AbortSignal) => {
    const request = readRequest.current;
    const index = id ? await readDetailPart(signal, () => izvor.odnosiPremaZadacima([id], { signal })) : null;
    return { request, relation: id && index ? index.relation(id) : null };
  }, [id, izvor]);
  const standing = useFocusedResource(loadRelation, { retainOnRefresh: true });
  const prilika = resource.data?.prilika?.id === id ? resource.data.prilika : null;
  const taskError = resource.error || !!resource.refreshError;
  const fresh = !resource.refreshing && !taskError ? prilika : null;
  const relationFailed = standing.error || !!standing.refreshError;
  const sameRead = !!resource.data && standing.data?.request === resource.data.request;
  const relationPending = !!fresh && !relationFailed && (standing.loading || standing.refreshing || !sameRead);
  const relation: TaskRelation = fresh && !relationFailed && !relationPending && standing.data?.relation
    ? standing.data.relation : { kind: 'UNKNOWN' };
  // What people asked about this task and what its owner answered is read here, beside the task, and not where it is drawn:
  // the section is hidden while the task reads again, and what was read must survive that. It reads once there is a task
  // to ask about, and a failed read stays on the section; it never takes the task with it.
  const questions = useTaskQaInline(prilika ? prilika.id : null);
  // R25: what my own Dogovori and my work area say about this task, read beside it for a task I have not applied to; the page is whole without it.
  const fit = useTaskFit({ prilika: fresh && !resource.loading && !resource.error ? fresh : null, relation, izvor, accountId, accountRevision });
  const scopeRef = useRef<ActionScope | null>(null);
  const [busy, setBusy] = useState(false);
  const [profileState, setProfileState] = useState<{ key: string; profileId: string; view: PublicProfileState } | null>(null);
  const profileRequest = useRef(0);

  useFocusEffect(useCallback(() => {
    const scope: ActionScope = { id, accountId, accountRevision, busy: false, refreshing: false };
    scopeRef.current = scope;
    setBusy(false);
    return () => { if (scopeRef.current === scope) scopeRef.current = null;
      profileRequest.current++; setProfileState(null); };
  }, [id, accountId, accountRevision]));

  function currentScope() {
    const scope = scopeRef.current;
    const session = sesijaSada();
    if (!scope || scope.id !== id || scope.accountId !== accountId || scope.accountRevision !== accountRevision
      || !accountId || session.user?.id !== accountId || session.accountRevision !== accountRevision) return null;
    return scope;
  }

  function navigate(action: () => void) {
    const scope = currentScope();
    if (!scope || scope.busy) return;
    scope.busy = true;
    setBusy(true);
    action();
  }

  function retry() {
    const scope = currentScope();
    if (!scope || scope.busy || scope.refreshing) return;
    scope.refreshing = true;
    const retryRelationOnly = fresh && relationFailed;
    const refresh = retryRelationOnly ? standing.refresh() : resource.refresh();
    if (!retryRelationOnly) void standing.refresh();
    void refresh.finally(() => { if (scopeRef.current === scope) scope.refreshing = false; });
  }

  function compose() {
    // A saved press from before refresh/blur/id/account change cannot navigate.
    if (!fresh || resource.loading || resource.error || resource.data?.request !== readRequest.current
      || fresh.primaNovePrijave !== true || relation.kind !== 'NONE') return;
    navigate(() => router.navigate({ pathname: '/prilike/[id]/prijava', params: { id: fresh.id } }));
  }

  // Asking, answering and the whole thread are one screen with its own journal and recovery. The section opens it by the
  // same route the link it replaced used, once, and never from a press kept from before this screen read its task again.
  // Whose task it is comes with the link: the server's own answer (the owner's thread or the public one), never a mode.
  function openQuestions(questionId?: string) {
    if (!fresh || resource.data?.request !== readRequest.current || !currentScope()) return;
    const own = questions.state.phase === 'ready' && questions.state.viewer === 'OWNER' ? '1' : '0';
    navigate(() => router.navigate({ pathname: '/pitanja-zadatka', params: { needId: fresh.id, own, ...(questionId ? { questionId } : {}) } }));
  }

  // Owner decision 3 (2026-09-16): the requester's public profile is a sheet over the
  // existing `javniProfil` read; opened only by an explicit press, retired with the scope.
  const profileKey = JSON.stringify([id, accountId, accountRevision]);
  const requesterProfile = profileState?.key === profileKey && (!fresh || profileState.profileId === fresh.narucilacProfilId)
    ? profileState.view : null;
  function openRequesterProfile() {
    const scope = currentScope();
    if (!scope || !fresh || resource.data?.request !== readRequest.current || requesterProfile?.loading) return;
    const request = ++profileRequest.current, profileId = fresh.narucilacProfilId;
    // An error from the "···" attempt belongs to the task: the profile opens without it, before anything is pressed there.
    setSafetyFailure(null);
    setProfileState({ key: profileKey, profileId, view: { loading: true, data: null } });
    void izvor.javniProfil(profileId)
      .then(value => { if (request === profileRequest.current && currentScope()) setProfileState({ key: profileKey, profileId, view: { loading: false, data: value?.profilId === profileId ? value : null } }); })
      .catch(() => { if (request === profileRequest.current && currentScope()) setProfileState({ key: profileKey, profileId, view: { loading: false, data: null } }); });
  }
  // F05: the poster is a person, not a profile; the server resolves the target before bezbednost opens.
  const safetyEntry = useSafetyEntry(fresh?.narucilacProfilId, { needId: fresh?.id ?? null });
  // The entry keeps its last error until the next press. The screen takes it only when an attempt finishes (busy goes from
  // true to false; the hook sets both in one callback, so they arrive in one render) and lets it go when the person moves
  // on: when the profile opens or closes (the sheet says its own) and when the screen comes back into focus. An entry that
  // comes back with its old error after the task was read again from empty is not an attempt, so it says nothing (review
  // r3b). A new attempt that fails the same way is said again.
  const [safetyFailure, setSafetyFailure] = useState<{ key: string; message: string | null } | null>(null);
  const safetyError = safetyFailure?.key === profileKey ? safetyFailure.message : null;
  const safetyWasBusy = useRef({ key: profileKey, busy: false });
  useEffect(() => {
    const busyNow = !!safetyEntry?.busy;
    if (safetyWasBusy.current.key === profileKey && safetyWasBusy.current.busy && !busyNow)
      setSafetyFailure({ key: profileKey, message: safetyEntry?.error ?? null });
    safetyWasBusy.current = { key: profileKey, busy: busyNow };
  }, [profileKey, safetyEntry?.busy, safetyEntry?.error]);
  useFocusEffect(useCallback(() => { setSafetyFailure(null); }, [setSafetyFailure]));
  const safety = safetyEntry ? { ...safetyEntry, error: safetyError } : undefined;
  function closeRequesterProfile() { profileRequest.current++; setProfileState(null); setSafetyFailure(null); }

  return <PublicNeedPresentation key={`${accountId}:${accountRevision}:${id}`}
    qa={fresh && !resource.loading && !resource.error && questions.state.phase !== 'idle' ? <TaskQaInline key={`${accountId}:${accountRevision}:${fresh.id}`} state={questions.state}
      disabled={busy} onRetry={questions.retry} onAsk={() => openQuestions()} onAnswer={openQuestions} onOpenAll={() => openQuestions()} /> : undefined}
    photos={fresh && !resource.loading && !resource.error ? <NeedPhotos needId={fresh.id} /> : undefined}
    map={fresh && fresh.priblizno && !resource.loading && !resource.error
      ? <LocationMapPreview points={[{ id: 'area', label: 'Približno mesto', latitude: fresh.priblizno.lat, longitude: fresh.priblizno.lng }]} coarse height={184}
        scopeKey={`${accountId}:${accountRevision}:${fresh.id}:${fresh.priblizno.lat}:${fresh.priblizno.lng}`} />
      : undefined}
    need={prilika} fit={fit} loading={!!id && resource.loading} error={taskError} missing={!prilika}
    stale={!!prilika && !fresh} busy={busy} canRetry={!!id}
    canApply={!!fresh && fresh.primaNovePrijave === true && relation.kind === 'NONE'}
    // When applying is not possible the screen says why and leads back to the other tasks, never to a dead end.
    onOtherTasks={() => navigate(() => router.dismissTo('/zadaci'))}
    relation={relation} relationPending={relationPending}
    onOwnTask={() => { if (fresh && resource.data?.request === readRequest.current && relation.kind === 'OWNER') navigate(() => router.navigate({ pathname: '/potrebe/[id]/pregled', params: { id: fresh.id } })); }}
    onOwnApplication={() => { if (resource.data?.request !== readRequest.current || relation.kind !== 'APPLIED') return;
      const { agreementId, applicationId } = relation;
      navigate(() => agreementId ? router.navigate({ pathname: '/dogovor/[id]', params: { id: agreementId } })
        : router.navigate({ pathname: '/moje-prijave', params: { prijavaId: applicationId } })); }}
    back={() => navigate(() => router.canGoBack() ? router.back() : router.dismissTo('/zadaci'))}
    retry={retry} apply={compose}
    // The system's share sheet, with the task's name and its public area only; a dismissed sheet is not an error, so nothing is said about it.
    onShare={fresh ? () => { void Share.share({ message: taskShareMessage(fresh) }, { dialogTitle: 'Podelite zadatak' }).catch(() => {}); } : undefined}
    onRequesterProfile={fresh ? openRequesterProfile : undefined} requesterProfile={requesterProfile} onCloseRequesterProfile={closeRequesterProfile}
    safety={safety}
    // The poster row asks for 56 px, the profile sheet for its large portrait. Without a photo, or while it cannot be
    // read, the row shows the one Avatar with the poster's letters (a drawn person when there is no name), as every
    // other person row does; ProfilePhoto's own stand-in drew a 15 px glyph there. The letters come from the copy on
    // screen, so the last loaded copy shown during a reload or after a failed read keeps them beside the name (review r3b).
    publicPhoto={(profileId, size) => <ProfilePhoto profileId={profileId} size={size ?? 96} initial={null}
      fallback={size === 32 || size === 56 ? <Avatar size={size}
        initials={prilika && profileId === prilika.narucilacProfilId ? inicijali(prilika.narucilacIme) : null} /> : undefined} />} />;
}
