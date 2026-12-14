/** Exact task and agreement Storage removal. SQL owns purpose, holds, references and attempts. */
import { hash, objectAbsent, only, row, uuid, type Row } from '../_shared/data-export.ts';
import type { ClosureTransport } from './closure.ts';

export type RetentionStorageAction = {
  jobId: string; actionId: string; attemptId: string; accountId: string;
  kind: 'STORAGE_DELETE'; state: 'PENDING' | 'DISPATCHED' | 'VERIFIED';
  bucket: 'profile-media' | 'agreement-voice'; objectPath: string; policySha256: string;
};
export class RetentionRejected extends Error {
  constructor(readonly code: string) { super(code); }
}
const invalid = () => new RetentionRejected('RETENTION_RESPONSE_INVALID');
function assertLive(signal: AbortSignal) {
  if (signal.aborted) throw new RetentionRejected('RETENTION_OUTCOME_UNKNOWN');
}
export function decodeRetentionStorageAction(value: unknown): RetentionStorageAction {
  const a = row(value);
  if (!a || !only(a, ['jobId', 'actionId', 'attemptId', 'accountId', 'kind', 'state', 'bucket', 'objectPath', 'policySha256'])
    || !uuid(a.jobId) || !uuid(a.actionId) || !uuid(a.attemptId) || !uuid(a.accountId) || !hash(a.policySha256)
    || a.kind !== 'STORAGE_DELETE' || typeof a.state !== 'string' || !['PENDING', 'DISPATCHED', 'VERIFIED'].includes(a.state)
    || typeof a.bucket !== 'string' || !['profile-media', 'agreement-voice'].includes(a.bucket)
    || typeof a.objectPath !== 'string') throw invalid();
  const parts = a.objectPath.split('/');
  const photo = a.bucket === 'profile-media' && ['v5', 'agreement-v5', 'group-photo-v5'].includes(parts[1])
    && /^[a-f0-9]{64}\.jpg$/.test(parts[3]);
  const voice = a.bucket === 'agreement-voice' && ['agreement-voice-v1', 'group-voice-v5'].includes(parts[1])
    && /^[a-f0-9]{64}\.m4a$/.test(parts[3]);
  if (parts.length !== 4 || parts[0] !== a.accountId || !uuid(parts[2]) || (!photo && !voice)) throw invalid();
  return a as RetentionStorageAction;
}
function keys(a: RetentionStorageAction) {
  return { p_job_id: a.jobId, p_action_id: a.actionId, p_attempt_id: a.attemptId };
}
function same(a: RetentionStorageAction, b: RetentionStorageAction) {
  return Object.keys(a).every(key => key === 'state'
    || a[key as keyof RetentionStorageAction] === b[key as keyof RetentionStorageAction]);
}

export async function executeRetentionStorageStep(t: ClosureTransport): Promise<Row> {
  assertLive(t.signal);
  const claim = await t.rpc('rpc_claim_retention_storage_action_service', {}, true);
  assertLive(t.signal);
  const c = row(claim);
  if (c?.kind === 'NONE' && only(c, ['kind'])) return c;
  if (c?.kind === 'NOT_READY' && only(c, ['kind', 'code'])
    && typeof c.code === 'string' && ['POLICY_NOT_READY', 'SOURCE_NOT_READY'].includes(c.code)) return c;
  let action = decodeRetentionStorageAction(claim);
  if (action.state === 'PENDING') {
    const result = row(await t.rpc('rpc_dispatch_retention_storage_action_service', keys(action), true));
    assertLive(t.signal);
    if (!result || !only(result, ['admitted', 'action']) || typeof result.admitted !== 'boolean') throw invalid();
    const dispatched = decodeRetentionStorageAction(result.action);
    if (!same(action, dispatched) || (result.admitted && dispatched.state !== 'DISPATCHED')) throw invalid();
    action = dispatched;
    if (result.admitted) {
      assertLive(t.signal);
      try {
        const response = await t.request(`/storage/v1/object/${action.bucket}`, {
          method: 'DELETE', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ prefixes: [action.objectPath] }),
        }, true);
        void response.body?.cancel().catch(() => undefined);
      } catch {
        // The response can be lost after Storage commits. Reconcile this exact
        // path without issuing another DELETE for the admitted attempt.
        assertLive(t.signal);
      }
      assertLive(t.signal);
    }
  }
  if (action.state === 'PENDING') throw invalid();
  const response = await t.request(`/storage/v1/object/${action.bucket}/${action.objectPath}`, { method: 'GET' }, true);
  assertLive(t.signal);
  const absent = await objectAbsent(response, t.signal);
  assertLive(t.signal);
  if (!absent) return { kind: 'PENDING', jobId: action.jobId, actionId: action.actionId, code: 'RETENTION_OUTCOME_UNKNOWN' };
  const complete = row(await t.rpc('rpc_complete_retention_storage_action_service', {
    ...keys(action), p_evidence: 'STORAGE_OBJECT_ABSENT',
  }, true));
  assertLive(t.signal);
  if (!complete || complete.evidence !== 'STORAGE_OBJECT_ABSENT') throw invalid();
  const { evidence: _evidence, ...document } = complete;
  const verified = decodeRetentionStorageAction(document);
  if (!same(action, verified) || verified.state !== 'VERIFIED') throw invalid();
  return { kind: 'STEP_VERIFIED', jobId: action.jobId, actionId: action.actionId };
}

export async function runRetentionStorageMaintenance(t: ClosureTransport, maxSteps: number) {
  if (!Number.isInteger(maxSteps) || maxSteps < 1 || maxSteps > 8) throw new RetentionRejected('RETENTION_INPUT_INVALID');
  const result = { checked: 0, verified: 0, pending: 0, blocked: 0, notReady: false };
  const seen = new Set<string>();
  for (let step = 0; step < maxSteps && !t.signal.aborted; step++) {
    try {
      const outcome = await executeRetentionStorageStep(t);
      if (outcome.kind === 'NONE') break;
      if (outcome.kind === 'NOT_READY') { result.notReady = true; break; }
      const actionId = String(outcome.actionId);
      if (seen.has(actionId)) break;
      seen.add(actionId);
      result.checked++;
      if (outcome.kind === 'STEP_VERIFIED') result.verified++;
      else { result.pending++; break; }
    } catch {
      result.blocked++;
      // A failed claim can be ambiguous. Leave it to the existing SQL lease
      // and next scheduled invocation, without spinning on the same action.
      break;
    }
  }
  assertLive(t.signal);
  return result;
}
