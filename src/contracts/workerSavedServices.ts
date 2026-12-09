import { decodeServiceHandoff, type ServiceHandoff } from './serviceHandoff';
import type { WorkerProviderCapacity } from './workerProviderCapacityReview';
import { WORKER_SERVICE_LIMIT } from './workerRegions';

/** Owned saved display facts only. They do not grant matching/activation rights. */
export type WorkerSavedServiceStatus = 'CONFIRMED' | 'PENDING' | 'UNCONFIRMED';
export type WorkerSavedServiceMode = Readonly<{
  mode: 'ON_SITE' | 'REMOTE'; status: WorkerSavedServiceStatus; handoff: ServiceHandoff | null;
}>;
export type WorkerSavedService = Readonly<{
  service: string; status: WorkerSavedServiceStatus; modes: readonly WorkerSavedServiceMode[];
  providerCapacity?: Readonly<{capacity:WorkerProviderCapacity;revision:number}>;
}>;
const record = (value: unknown): value is Record<string, unknown> => !!value && typeof value === 'object' && !Array.isArray(value);
const status = (value: unknown): value is WorkerSavedServiceStatus => ['CONFIRMED', 'PENDING', 'UNCONFIRMED'].includes(value as string);

/** No string/global-mode inference. An absent old-server extension is handled by
 * the receipt decoder; a present malformed extension must never become consent. */
export function decodeWorkerSavedServices(value: unknown, version:'WORKER_SAVED_SERVICES_V1'|'WORKER_SAVED_SERVICES_V2'='WORKER_SAVED_SERVICES_V1'): WorkerSavedService[] | null {
  if (!Array.isArray(value) || value.length > WORKER_SERVICE_LIMIT) return null;
  const services: WorkerSavedService[] = [], seen = new Set<string>();
  for (const row of value) {
    if (!record(row) || Object.keys(row).some(key => !['service', 'status', 'modes', ...(version==='WORKER_SAVED_SERVICES_V2'?['providerCapacity']:[])].includes(key))
      || typeof row.service !== 'string' || !row.service.trim() || row.service.length > 500 || /[\u0000-\u001f\u007f]/.test(row.service)
      || seen.has(row.service) || !status(row.status) || !Array.isArray(row.modes) || row.modes.length > 4) return null;
    seen.add(row.service);
    const modes: WorkerSavedServiceMode[] = [], modeSeen = new Set<string>();
    for (const item of row.modes) {
      if (!record(item) || Object.keys(item).some(key => !['mode', 'status', 'handoff'].includes(key))
        || (item.mode !== 'REMOTE' && item.mode !== 'ON_SITE') || !status(item.status)) return null;
      const key = `${item.mode}:${item.status}`;
      if (modeSeen.has(key)) return null;
      modeSeen.add(key);
      const handoff = item.handoff === null ? null : decodeServiceHandoff(item.handoff);
      if (item.handoff !== null && (!handoff || item.mode !== 'REMOTE')) return null;
      modes.push({ mode: item.mode, status: item.status, handoff });
    }
    const hasPending = modes.some(mode => mode.status === 'PENDING');
    const hasUnconfirmed = modes.some(mode => mode.status === 'UNCONFIRMED');
    const hasConfirmed = modes.some(mode => mode.status === 'CONFIRMED');
    if ((hasPending && row.status !== 'PENDING')
      || (row.status === 'CONFIRMED' && (!hasConfirmed || hasUnconfirmed))
      || (row.status === 'UNCONFIRMED' && hasConfirmed && !hasUnconfirmed)) return null;
    let providerCapacity: WorkerSavedService['providerCapacity'];
    if(version==='WORKER_SAVED_SERVICES_V2'){
      const c=row.providerCapacity;
      if(!record(c)||Object.keys(c).length!==2||!Object.hasOwn(c,'capacity')||!Object.hasOwn(c,'revision')||
        typeof c.revision!=='number'||!Number.isSafeInteger(c.revision)||c.revision<0||c.revision>2147483647||
        (c.capacity==='UNKNOWN'?c.revision!==0:(!['PRIVATE','BUSINESS'].includes(c.capacity as string)||c.revision===0||!hasConfirmed)))return null;
      providerCapacity={capacity:c.capacity as WorkerProviderCapacity,revision:c.revision};
    }
    services.push({ service: row.service, status: row.status, modes, ...(providerCapacity?{providerCapacity}:{}) });
  }
  return services;
}

/** WI-20: the CONFIRMED execution scope of one saved service, read only from its confirmed modes. A pending or
 * unconfirmed mode never widens the scope, so an unconfirmed second mode can never show as BOTH. */
export type WorkerSavedServiceScope = 'ON_SITE' | 'REMOTE' | 'BOTH' | null;
export function savedServiceScope(service: WorkerSavedService | undefined): WorkerSavedServiceScope {
  const confirmed = new Set((service?.modes ?? []).filter(mode => mode.status === 'CONFIRMED').map(mode => mode.mode));
  return confirmed.has('ON_SITE') && confirmed.has('REMOTE') ? 'BOTH' : confirmed.has('ON_SITE') ? 'ON_SITE'
    : confirmed.has('REMOTE') ? 'REMOTE' : null;
}
/** Spoken and shown text of a confirmed scope: three different texts for the three scopes. */
export const savedServiceScopeText: Record<Exclude<WorkerSavedServiceScope, null>, string> = {
  ON_SITE: 'na lokaciji', REMOTE: 'na daljinu', BOTH: 'na lokaciji i na daljinu',
};
