/** P3 — trusted retention schedule as the server projects it. */

export type RetentionRule = {
  dataClass: string;
  purpose: string;
  retentionPeriod: string;
  deletionTrigger: string;
  exceptionRule: string;
  legalBasis: string;
};

export type RetentionPolicyNotReadyReason =
  | 'RETENTION_POLICY_NOT_PUBLISHED'
  | 'RETENTION_POLICY_AMBIGUOUS'
  | 'RETENTION_POLICY_INCOMPLETE';

/**
 * Fail-closed by design: `ready` is false until authorized operations publish
 * one policy that covers every active required data class. Execution (purge)
 * is never admitted by this projection.
 */
export type RetentionPolicyStatus =
  | { ready: false; reason: RetentionPolicyNotReadyReason; missingDataClasses: string[] }
  | { ready: true; policyVersion: string; effectiveAt: string; rules: RetentionRule[] };

export type RetentionDatasetStatus = {
  ready: boolean;
  reason: null | 'POLICY_NOT_READY' | 'SOURCE_NOT_READY';
} & ({
  dataset: 'AI_ABANDONED_UNBOUND' | 'NEED_TERMINAL_UNAGREED' | 'LEGAL_CONSENT_CLOSED';
  dataClass: 'AI_VOLATILE' | 'NEED_PUBLIC' | 'LEGAL_CONSENT';
  action: 'DELETE';
} | {
  dataset: 'AGREEMENT_MESSAGES';
  dataClass: 'AGREEMENT_MESSAGES';
  action: 'REDACT_CONTENT_AND_DELETE_MEDIA';
  scope: 'PROVEN_COMPLETED_ONLY' | 'PROVEN_COMPLETED_OR_CANCELLED';
  calendarYears: 1;
  calendarZone: 'UTC';
} | {
  dataset: 'MEDIA_UPLOAD_UNFINISHED';
  dataClass: 'MEDIA_OBJECTS';
  action: 'DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT';
  scope: 'PROCESSING_STAGED_ONLY';
  retentionSeconds: 86400;
} | {
  dataset: 'AGREEMENT_CORE';
  dataClass: 'AGREEMENT_CORE';
  action: 'MINIMIZE_COMPLETED_PRESERVE_RECEIPTS';
  scope: 'PROVEN_COMPLETED_ONLY';
  calendarYears: 3;
  calendarZone: 'UTC';
} | {
  dataset: 'TECHNICAL_LOGS_30D';
  dataClass: 'AUDIT_SECURITY_LOGS';
  action: 'DELETE_SETTLED_OPERATIONS';
  scope: 'SETTLED_EXPORT_RETENTION_EVENTS_ONLY';
  retentionSeconds: 2592000;
} | {
  dataset: 'NOTIFICATION_TECHNICAL_30D';
  dataClass: 'NOTIFICATION_DELIVERY';
  action: 'MINIMIZE_TERMINAL_TRANSPORT_PRESERVE_REPLAY';
  scope: 'PUSH_ONLY_TERMINAL_TRANSPORT';
  retentionSeconds: 2592000;
} | {
  dataset: 'SECURITY_LOGS_90D';
  dataClass: 'AUDIT_SECURITY_LOGS';
  action: 'DELETE_ACCESS_LOGS_PRESERVE_CASES';
  scope: 'OPERATOR_ACCESS_AND_BLOCK_EVENTS_ONLY';
  retentionSeconds: 7776000;
});

/** Dataset-specific admission. A published policy, executable source and the
 * outcome of one person's deletion are separate facts. */
export type RetentionExecutionStatus = {
  engineVersion: 'P3_AI_ABANDONED_UNBOUND_V1' | 'O10_RETENTION_V2' | 'R10_RETENTION_V3' | 'R10_RETENTION_V4' | 'R10_RETENTION_V5' | 'R10_RETENTION_V6' | 'R10_RETENTION_V7';
  executionAdmitted: boolean;
  policyVersion: string | null;
  datasets: RetentionDatasetStatus[];
  unsupportedDataClasses: string[];
  storageCleanup: 'NOT_APPLICABLE' | 'TASK_OWNED_MEDIA_ONLY' | 'TASK_AND_COMPLETED_AGREEMENT_MEDIA' | 'TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA' | 'TASK_TERMINAL_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA';
};
