import { useCallback } from 'react';
import { publicProfileClientService } from '../../data/publicProfileClientService';
import { workTrustClientService, type MyWorkStats } from '../../data/workTrustClientService';
import { useFocusedResource } from '../../hooks/useFocusedResource';
import { FigureCell, FigureCellError, FigureCellPlaceholder, finishedFigure, type FigureRefresh } from './ProfileFigures';
import { ReliabilityFigure, type ProfileStatsState } from './ProfileStats';

/** One account-wide count, or null when it could not be read (never a made-up zero). */
export type FinishedView = { kind: 'loading' } | { kind: 'ready'; count: number | null; refresh?: FigureRefresh };

/**
 * "Završeno" as the profile draws it (8 Oct 2026, "Lice i tri broja"): the second of the three figures, the number of Dogovori the person
 * finished across both roles, written under the face as "9 završenih". It replaces the section "Završeni Dogovori" with its two
 * rows and its word "Pogledajte": with `onOpen` the figure itself is the way to the Dogovori that were finished (the Dogovori screen takes
 * `odeljak: 'istorija'`). Presentation only: the container below reads the count. An unavailable count is never shown as zero:
 * the cell says so and offers "Osvežite" in the same place.
 */
export function FinishedAgreements({ view, onOpen, onRefresh }: {
  view: FinishedView;
  /** Opens the finished Dogovori. Absent: the figure is only a figure. */ onOpen?: () => void;
  onRefresh: () => void;
}) {
  if (view.kind === 'loading') return <FigureCellPlaceholder label="Proveravamo završene Dogovore…" />;
  if (view.count === null) {
    return <FigureCellError message="Broj završenih trenutno nije dostupan." retryLabel="Osvežite pregled završenih Dogovora" onRetry={onRefresh} />;
  }
  const figure = finishedFigure(view.count);
  return <FigureCell testID="profile-work-summary" figure={onOpen ? { ...figure, hint: 'Otvara završene Dogovore.' } : figure}
    onPress={onOpen} refresh={view.refresh} />;
}

/**
 * The public profile count is account-wide when a requester profile exists. Worker statistics remain role-specific
 * for reliability and supply the count when there is no requester profile, including paused worker profiles.
 * Both reads are account/focus fenced; a slow requester read cannot hide an available reliability figure.
 */
export function ProfileWorkSummary({ requesterProfileId, workerProfileId, onOpen }: {
  requesterProfileId: string | null; workerProfileId: string | null;
  /** Opens the finished Dogovori. Absent: the summary is only a summary. */ onOpen?: () => void;
}) {
  const requesterId = requesterProfileId !== workerProfileId ? requesterProfileId : null;
  const loadWorker = useCallback(async (): Promise<MyWorkStats | null> => {
    if (!workerProfileId) return null;
    const result = await workTrustClientService.myStats();
    if (!result.ok) throw new Error(result.kod);
    if (!result.podatak.hasWorkerProfile || result.podatak.profileId !== workerProfileId) throw new Error('WORK_STATS_PROFILE_MISMATCH');
    return result.podatak;
  }, [workerProfileId]);
  const loadRequester = useCallback(async (signal: AbortSignal): Promise<number | null> => {
    if (!requesterId) return null;
    const profile = await publicProfileClientService.javniProfil(requesterId, signal);
    const count = profile?.poverenje?.zavrseniBroj;
    if (profile?.profilId !== requesterId || profile.uloga !== 'narucilac' ||
      typeof count !== 'number' || !Number.isSafeInteger(count) || count < 0) throw new Error('REQUESTER_COUNT_UNAVAILABLE');
    return count;
  }, [requesterId]);
  const worker = useFocusedResource(loadWorker, { retainOnRefresh: true, coalesce: true });
  const requester = useFocusedResource(loadRequester, { retainOnRefresh: true, coalesce: true });
  if (!requesterProfileId && !workerProfileId) return null;
  const refreshCount = () => { if (requesterId) void requester.refresh(); else if (workerProfileId) void worker.refresh(); };
  const refreshWorker = () => { if (workerProfileId) void worker.refresh(); };
  const countRead = requesterId ? requester : worker;
  const countRefresh: FigureRefresh = { refreshing: countRead.refreshing, error: !!countRead.refreshError,
    retryLabel: 'Osvežite pregled završenih Dogovora', onRetry: refreshCount };
  const view: FinishedView = requesterId
    ? requester.loading ? { kind: 'loading' } : { kind: 'ready', count: requester.error ? null : requester.data, refresh: countRefresh }
    : worker.loading ? { kind: 'loading' } : { kind: 'ready', count: worker.error ? null : worker.data?.agreementsCompleted ?? null, refresh: countRefresh };
  const stats: ProfileStatsState = worker.loading ? { kind: 'loading' }
    : worker.error || !worker.data ? { kind: 'error', onRetry: refreshWorker } : { kind: 'ready', stats: worker.data,
      refresh: { refreshing: worker.refreshing, error: !!worker.refreshError, retryLabel: 'Osvežite podatke o Dogovorima', onRetry: refreshWorker } };
  return <><FinishedAgreements view={view} onOpen={onOpen} onRefresh={refreshCount} />
    {workerProfileId ? <ReliabilityFigure state={stats} /> : null}</>;
}
