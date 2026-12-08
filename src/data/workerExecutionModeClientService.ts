import { readReceipt, timestamp, uuid } from './serverReceipt';
import { decodeWorkerSavedServices, type WorkerSavedService } from '../contracts/workerSavedServices';

export type WorkerExecutionMode = 'ON_SITE' | 'REMOTE';
export type WorkerExecutionModeReceipt = {
  workerProfileId: string;
  confirmed: boolean;
  modes: WorkerExecutionMode[];
  confirmedAt: string | null;
  /** Undefined on the legacy reader; never fill from an AI conversation draft. */
  services?: readonly WorkerSavedService[];
  providerCapacityIncluded?: boolean;
};

export function canonicalWorkerExecutionModes(modes: readonly WorkerExecutionMode[]): WorkerExecutionMode[] {
  const result: WorkerExecutionMode[] = [];
  if (modes.includes('ON_SITE')) result.push('ON_SITE');
  if (modes.includes('REMOTE')) result.push('REMOTE');
  return result;
}

export function decodeWorkerExecutionModeReceipt(value: unknown, profileId: string): WorkerExecutionModeReceipt {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error('WORKER_MODE_INVALID_RECEIPT');
  const row = value as Record<string, unknown>;
  if (row.workerProfileId !== profileId || typeof row.confirmed !== 'boolean' || !Array.isArray(row.modes)
    || row.modes.some(mode => mode !== 'ON_SITE' && mode !== 'REMOTE')
    || row.modes.length > 2 || new Set(row.modes).size !== row.modes.length
    || (row.confirmed ? row.modes.length < 1 : row.modes.length !== 0)
    || (row.confirmed ? !timestamp(row.confirmedAt) : row.confirmedAt !== null)) throw new Error('WORKER_MODE_INVALID_RECEIPT');
  const hasServices = 'servicesVersion' in row || 'services' in row;
  const version=row.servicesVersion;
  if(hasServices&&version!=='WORKER_SAVED_SERVICES_V1'&&version!=='WORKER_SAVED_SERVICES_V2')throw new Error('WORKER_MODE_INVALID_RECEIPT');
  const services = hasServices ? decodeWorkerSavedServices(row.services,version as 'WORKER_SAVED_SERVICES_V1'|'WORKER_SAVED_SERVICES_V2') : undefined;
  if (hasServices && !services) throw new Error('WORKER_MODE_INVALID_RECEIPT');
  return { workerProfileId: profileId, confirmed: row.confirmed,
    modes: canonicalWorkerExecutionModes(row.modes as WorkerExecutionMode[]),
    confirmedAt: row.confirmed ? row.confirmedAt as string : null,
    ...(services ? { services } : {}), ...(version==='WORKER_SAVED_SERVICES_V2'?{providerCapacityIncluded:true}:{}) };
}

export const workerExecutionModeClientService = {
  async read(accountId: string, accountRevision: number, profileId: string, signal?: AbortSignal): Promise<WorkerExecutionModeReceipt> {
    if (!uuid(accountId) || !uuid(profileId)) throw new Error('WORKER_PROFILE_REQUIRED');
    // The screen already read its own worker profile. The existing RPC checks
    // auth.uid() and exact profile ownership itself; do not fetch Auth/profile again.
    const result = await readReceipt({ account: { accountId, accountRevision }, signal,
      rpc: 'rpc_get_worker_execution_modes', args: { p_worker_profile_id: profileId, p_include_provider_capacity: true },
      errors: { WORKER_PROFILE_NOT_OWNED: 'Radni profil nije dostupan.' },
      fallback: 'WORKER_MODE_READ_FAILED', invalid: 'WORKER_MODE_INVALID_RECEIPT',
      decode(raw) {
        try { const receipt = decodeWorkerExecutionModeReceipt(raw, profileId); return receipt.providerCapacityIncluded ? receipt : null; }
        catch { return null; }
      },
    });
    if (!result.ok) throw new Error(result.kod);
    return result.podatak;
  },
};
