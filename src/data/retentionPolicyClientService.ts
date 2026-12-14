import type { RetentionDatasetStatus, RetentionExecutionStatus, RetentionPolicyStatus, RetentionRule } from '../contracts/retentionPolicy';
import type { Ishod } from './ports';
import { readReceipt, record, timestamp } from './serverReceipt';

const errors = { AUTH_REQUIRED: 'Prijavite se da vidite rokove čuvanja podataka.' };
const classCode = (value: unknown): value is string => typeof value === 'string' && /^[A-Z][A-Z0-9_]{2,79}$/.test(value);
const count = (value: unknown): value is number => typeof value === 'number' && Number.isInteger(value) && value >= 0 && value <= 2_147_483_647;
function text(value: unknown, min: number, max: number): value is string {
  if (typeof value !== 'string') return false;
  const length = [...value.trim()].length;
  return length >= min && length <= max;
}
function classes(value: unknown): string[] | null {
  if (!Array.isArray(value) || !value.every(classCode) || new Set(value).size !== value.length) return null;
  return [...value];
}
function rule(value: unknown): RetentionRule | null {
  const row = record(value);
  if (!row || !classCode(row.dataClass) || !text(row.purpose, 10, 1000) || !text(row.retentionPeriod, 2, 500)
    || !text(row.deletionTrigger, 5, 1000) || !text(row.exceptionRule, 3, 2000) || !text(row.legalBasis, 5, 1000)) return null;
  return { dataClass: row.dataClass, purpose: row.purpose, retentionPeriod: row.retentionPeriod,
    deletionTrigger: row.deletionTrigger, exceptionRule: row.exceptionRule, legalBasis: row.legalBasis };
}

function policyStatus(value: unknown): RetentionPolicyStatus | null {
  const row = record(value);
  if (!row || row.executionAdmitted !== false || !count(row.requiredDataClasses)) return null;
  if (row.ready === false) {
    if (row.reason === 'RETENTION_POLICY_NOT_PUBLISHED' || row.reason === 'RETENTION_POLICY_AMBIGUOUS') {
      if (row.missingDataClasses !== undefined || row.rules !== undefined) return null;
      return { ready: false, reason: row.reason, missingDataClasses: [] };
    }
    if (row.reason !== 'RETENTION_POLICY_INCOMPLETE' || !text(row.policyVersion, 1, 80)
      || !count(row.coveredDataClasses) || row.coveredDataClasses >= row.requiredDataClasses) return null;
    const missing = classes(row.missingDataClasses);
    if (!missing || missing.length !== row.requiredDataClasses - row.coveredDataClasses) return null;
    return { ready: false, reason: row.reason, missingDataClasses: missing };
  }
  if (row.ready !== true || row.reason !== null || !text(row.policyVersion, 1, 80) || !timestamp(row.effectiveAt)
    || !text(row.counselReference, 3, 500) || row.coveredDataClasses !== row.requiredDataClasses
    || !Array.isArray(row.rules) || row.rules.length === 0 || row.rules.length < row.requiredDataClasses) return null;
  const rules: RetentionRule[] = [];
  const seen = new Set<string>();
  for (const raw of row.rules) {
    const parsed = rule(raw);
    // A single invalid/duplicate row invalidates the whole receipt; never filter
    // malformed rules into an apparently complete published schedule.
    if (!parsed || seen.has(parsed.dataClass)) return null;
    rules.push(parsed);
    seen.add(parsed.dataClass);
  }
  return { ready: true, policyVersion: row.policyVersion, effectiveAt: row.effectiveAt, rules };
}

function executionStatus(value: unknown): RetentionExecutionStatus | null {
  const row = record(value);
  if (!row || (row.engineVersion !== 'P3_AI_ABANDONED_UNBOUND_V1' && row.engineVersion !== 'O10_RETENTION_V2'
      && row.engineVersion !== 'R10_RETENTION_V3' && row.engineVersion !== 'R10_RETENTION_V4' && row.engineVersion !== 'R10_RETENTION_V5' && row.engineVersion !== 'R10_RETENTION_V6' && row.engineVersion !== 'R10_RETENTION_V7')
    || typeof row.executionAdmitted !== 'boolean' || !Array.isArray(row.datasets)
    || !(row.policyVersion === null || text(row.policyVersion, 1, 80))) return null;
  const operational = row.engineVersion === 'R10_RETENTION_V7';
  const core = operational || row.engineVersion === 'R10_RETENTION_V6';
  const unfinishedUploads = core || row.engineVersion === 'R10_RETENTION_V5';
  const agreement = unfinishedUploads || row.engineVersion === 'R10_RETENTION_V4';
  const successor = row.engineVersion !== 'P3_AI_ABANDONED_UNBOUND_V1';
  const datasetCount = operational ? 9 : core ? 6 : unfinishedUploads ? 5 : agreement ? 4 : row.engineVersion === 'R10_RETENTION_V3' ? 3 : successor ? 2 : 1;
  // The approved cancellation successor retains the existing engine. Require
  // its paired storage/dataset capability; an old receipt never borrows it.
  const terminalAgreements = operational && row.storageCleanup === 'TASK_TERMINAL_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA';
  const storageCleanup = terminalAgreements ? 'TASK_TERMINAL_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA'
    : unfinishedUploads ? 'TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA'
    : agreement ? 'TASK_AND_COMPLETED_AGREEMENT_MEDIA' : successor ? 'TASK_OWNED_MEDIA_ONLY' : 'NOT_APPLICABLE';
  if (row.datasets.length !== datasetCount || row.storageCleanup !== storageCleanup) return null;
  const unsupported = classes(row.unsupportedDataClasses);
  if (!unsupported || unsupported.includes('AI_VOLATILE') || (successor && unsupported.includes('NEED_PUBLIC'))
    || (datasetCount >= 3 && unsupported.includes('LEGAL_CONSENT'))
    || (agreement && unsupported.includes('AGREEMENT_MESSAGES'))
    || (unfinishedUploads && unsupported.includes('MEDIA_OBJECTS')) || (core && unsupported.includes('AGREEMENT_CORE'))
    || (operational && (unsupported.includes('AUDIT_SECURITY_LOGS') || unsupported.includes('NOTIFICATION_DELIVERY')))) return null;
  const datasets: RetentionDatasetStatus[] = [];
  const expected = [['AI_ABANDONED_UNBOUND', 'AI_VOLATILE'], ['NEED_TERMINAL_UNAGREED', 'NEED_PUBLIC'], ['LEGAL_CONSENT_CLOSED', 'LEGAL_CONSENT']] as const;
  for (let i = 0; i < row.datasets.length; i++) {
    const item = record(row.datasets[i]);
    if (!item || typeof item.ready !== 'boolean') return null;
    if (item.ready ? item.reason !== null || row.policyVersion === null
      : item.reason !== 'POLICY_NOT_READY' && item.reason !== 'SOURCE_NOT_READY') return null;
    if (i >= 6) {
      const scopes = [
        { dataset: 'TECHNICAL_LOGS_30D', dataClass: 'AUDIT_SECURITY_LOGS', action: 'DELETE_SETTLED_OPERATIONS',
          scope: 'SETTLED_EXPORT_RETENTION_EVENTS_ONLY', retentionSeconds: 2592000 },
        { dataset: 'NOTIFICATION_TECHNICAL_30D', dataClass: 'NOTIFICATION_DELIVERY', action: 'MINIMIZE_TERMINAL_TRANSPORT_PRESERVE_REPLAY',
          scope: 'PUSH_ONLY_TERMINAL_TRANSPORT', retentionSeconds: 2592000 },
        { dataset: 'SECURITY_LOGS_90D', dataClass: 'AUDIT_SECURITY_LOGS', action: 'DELETE_ACCESS_LOGS_PRESERVE_CASES',
          scope: 'OPERATOR_ACCESS_AND_BLOCK_EVENTS_ONLY', retentionSeconds: 7776000 },
      ] as const;
      const expectedScope = scopes[i - 6];
      if (!operational || !expectedScope || Object.keys(item).length !== 7
        || item.dataset !== expectedScope.dataset || item.dataClass !== expectedScope.dataClass
        || item.action !== expectedScope.action || item.scope !== expectedScope.scope
        || item.retentionSeconds !== expectedScope.retentionSeconds) return null;
      datasets.push({ ...expectedScope, ready: item.ready, reason: item.reason as RetentionDatasetStatus['reason'] });
    } else if (i === 5) {
      if (Object.keys(item).length !== 8 || item.dataset !== 'AGREEMENT_CORE' || item.dataClass !== 'AGREEMENT_CORE'
        || item.action !== 'MINIMIZE_COMPLETED_PRESERVE_RECEIPTS' || item.scope !== 'PROVEN_COMPLETED_ONLY'
        || item.calendarYears !== 3 || item.calendarZone !== 'UTC') return null;
      datasets.push({ dataset: 'AGREEMENT_CORE', dataClass: 'AGREEMENT_CORE', action: 'MINIMIZE_COMPLETED_PRESERVE_RECEIPTS',
        scope: 'PROVEN_COMPLETED_ONLY', calendarYears: 3, calendarZone: 'UTC', ready: item.ready,
        reason: item.reason as RetentionDatasetStatus['reason'] });
    } else if (i === 4) {
      if (Object.keys(item).length !== 7 || item.dataset !== 'MEDIA_UPLOAD_UNFINISHED' || item.dataClass !== 'MEDIA_OBJECTS'
        || item.action !== 'DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT' || item.scope !== 'PROCESSING_STAGED_ONLY'
        || item.retentionSeconds !== 86400) return null;
      datasets.push({ dataset: 'MEDIA_UPLOAD_UNFINISHED', dataClass: 'MEDIA_OBJECTS',
        action: 'DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT', scope: 'PROCESSING_STAGED_ONLY', retentionSeconds: 86400,
        ready: item.ready, reason: item.reason as RetentionDatasetStatus['reason'] });
    } else if (i === 3) {
      const scope = terminalAgreements ? 'PROVEN_COMPLETED_OR_CANCELLED' : 'PROVEN_COMPLETED_ONLY';
      if (Object.keys(item).length !== 8 || item.dataset !== 'AGREEMENT_MESSAGES' || item.dataClass !== 'AGREEMENT_MESSAGES'
        || item.action !== 'REDACT_CONTENT_AND_DELETE_MEDIA' || item.scope !== scope
        || item.calendarYears !== 1 || item.calendarZone !== 'UTC') return null;
      datasets.push({ dataset: 'AGREEMENT_MESSAGES', dataClass: 'AGREEMENT_MESSAGES', action: 'REDACT_CONTENT_AND_DELETE_MEDIA',
        scope, calendarYears: 1, calendarZone: 'UTC', ready: item.ready,
        reason: item.reason as RetentionDatasetStatus['reason'] });
    } else {
      if (item.dataset !== expected[i][0] || item.dataClass !== expected[i][1] || item.action !== 'DELETE') return null;
      datasets.push({ dataset: expected[i][0], dataClass: expected[i][1], action: 'DELETE', ready: item.ready,
        reason: item.reason as RetentionDatasetStatus['reason'] });
    }
  }
  if (row.executionAdmitted !== datasets.some(item => item.ready)) return null;
  return { engineVersion: row.engineVersion, executionAdmitted: row.executionAdmitted, policyVersion: row.policyVersion,
    datasets, unsupportedDataClasses: unsupported, storageCleanup };
}

/** Read-only server receipts, fenced to the current account incarnation. A
 * published schedule and a particular executable adapter are separate facts. */
export const retentionPolicyClientService = {
  readStatus(): Promise<Ishod<RetentionPolicyStatus>> {
    return readReceipt({ rpc: 'rpc_get_retention_policy_status', args: {}, decode: policyStatus, errors,
      fallback: 'RETENTION_POLICY_READ_FAILED', invalid: 'RETENTION_POLICY_INVALID_RESPONSE' });
  },
  readExecutionStatus(): Promise<Ishod<RetentionExecutionStatus>> {
    return readReceipt({ rpc: 'rpc_get_retention_execution_status', args: {}, decode: executionStatus, errors,
      fallback: 'RETENTION_EXECUTION_READ_FAILED', invalid: 'RETENTION_EXECUTION_INVALID_RESPONSE' });
  },
};
