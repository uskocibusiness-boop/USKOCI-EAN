import type { ServiceHandoff } from './serviceHandoff.mjs';
export type WorkerServiceMode = { service: string; mode: 'REMOTE' | 'ON_SITE'; categoryId: string; handoff?: ServiceHandoff };
export type WorkerDraftServiceMode = WorkerServiceMode | { service: string; mode: 'REMOTE' | 'ON_SITE'; categoryId: string | null; handoff?: ServiceHandoff; proposal: Record<string, unknown> };
export type WorkerServiceModeContext = {
  schemaVersion: 'WORKER_SERVICE_MODE_CONTEXT_V1'; revision: number;
  savedServices: WorkerServiceMode[]; draftServices: WorkerDraftServiceMode[]; unresolvedServices: string[];
};
export function readWorkerServiceModeContext(context: Record<string, any>): WorkerServiceModeContext;
export function workerServiceModeSchema(schema: Record<string, any>): Record<string, any>;
export function workerServiceModeInstruction(context: WorkerServiceModeContext, includeContext?: boolean, includeClassification?: boolean): string;
export type WorkerModeRequest = {service: string; modes: Array<'REMOTE' | 'ON_SITE'>; evidence: string; handoff?: ServiceHandoff};
export function workerModeRequests(serviceModeChangesJson: unknown, context: {messages: Array<{role: string; body?: unknown}>},
  offered: ReadonlyMap<string, unknown>): Map<string, WorkerModeRequest>;
export function workerFinishModeChanges(serviceModeChangesJson: unknown, context: Record<string, any>, currentText: string): string;
export function recoverWorkerExistingIdentity(input: {
  raw: Record<string, any>; inspection: any; context: Record<string, any>;
  modeContext: WorkerServiceModeContext; catalog: any;
}): {output: Record<string, any>; recoveredCount: number};
export function preserveWorkerServiceModes(input: {
  raw: Record<string, any>; hints: Record<string, any>[]; context: Record<string, any>;
  modeContext: WorkerServiceModeContext; catalog: any;
}): { output: Record<string, any>; hints: Record<string, any>[]; preserved: boolean; preservedServices: string[]; unresolvedChanges: string[] };

// The runtime module validates every row against the server-owned revision.
export type WorkerProviderCapacity = 'PRIVATE' | 'BUSINESS' | 'UNKNOWN';
export type WorkerProviderCapacityContextRow = {
  service: string; categoryId: string | null; capacity: WorkerProviderCapacity; previousRevision: number;
};
export type WorkerProviderCapacityContext = {
  schemaVersion: 'WORKER_PROVIDER_CAPACITY_CONTEXT_V1'; revision: number; services: WorkerProviderCapacityContextRow[];
};
export type WorkerProviderCapacityProposal = {
  service: string; capacity: 'PRIVATE' | 'BUSINESS'; evidence: string;
};
export type WorkerBoundProviderCapacityProposal = WorkerProviderCapacityProposal & {
  categoryId: string | null; previousRevision: number;
};
export function workerProviderCapacitySchema(schema: Record<string, any>): Record<string, any>;
export function workerProviderCapacityInstruction(): string;
export function readWorkerProviderCapacityContext(context: Record<string, any>): WorkerProviderCapacityContext | null;
export function workerProviderCapacityPromptContext(owned: WorkerProviderCapacityContext): Array<Pick<WorkerProviderCapacityContextRow, 'service' | 'categoryId' | 'capacity'>>;
export function inspectWorkerProviderCapacityChanges(raw: unknown, context: { messages: Array<{ role: string; body?: unknown }> },
  effectiveSkills: readonly string[], owned?: readonly WorkerProviderCapacityContextRow[]): {
  changes: WorkerProviderCapacityProposal[]; invalidServices: string[]; valid: boolean;
};
export function workerProviderCapacityFailureMessage(invalidServices: readonly string[]): string;
export function workerModeRejectedReply(message: unknown): string;
export function bindWorkerProviderCapacityProposals(raw: unknown, context: { messages: Array<{ role: string; body?: unknown }> },
  effectiveSkills: readonly string[], owned: WorkerProviderCapacityContext): {
  changes: WorkerBoundProviderCapacityProposal[]; invalidServices: string[]; valid: boolean;
};
