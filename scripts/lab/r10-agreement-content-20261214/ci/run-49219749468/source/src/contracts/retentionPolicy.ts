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
  scope: 'PROVEN_COMPLETED_ONLY';
  calendarYears: 1;
  calendarZone: 'UTC';
});

/** Dataset-specific admission. A published policy, executable source and the
 * outcome of one person's deletion are separate facts. */
export type RetentionExecutionStatus = {
  engineVersion: 'P3_AI_ABANDONED_UNBOUND_V1' | 'O10_RETENTION_V2' | 'R10_RETENTION_V3' | 'R10_RETENTION_V4';
  executionAdmitted: boolean;
  policyVersion: string | null;
  datasets: RetentionDatasetStatus[];
  unsupportedDataClasses: string[];
  storageCleanup: 'NOT_APPLICABLE' | 'TASK_OWNED_MEDIA_ONLY' | 'TASK_AND_COMPLETED_AGREEMENT_MEDIA';
};
