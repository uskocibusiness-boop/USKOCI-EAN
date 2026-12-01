import type { SupportDetail, SupportEvidence, SupportAppeal } from '../../data/supportCaseTypes';

/** Index the already authorized page without sorting or dropping rows.
 * The caller owns the snapshot lifetime; no module cache or cross-case state. */
export function indexSupportThread(detail: Pick<SupportDetail, 'decisions' | 'evidence' | 'appeals'>) {
  const decisions = new Map(detail.decisions.map(decision => [decision.id, decision]));
  const evidenceByEvent = new Map<string, SupportEvidence[]>();
  const appealsByDecision = new Map<string, SupportAppeal[]>();
  for (const row of detail.evidence) {
    const group = evidenceByEvent.get(row.eventId);
    if (group) group.push(row); else evidenceByEvent.set(row.eventId, [row]);
  }
  for (const row of detail.appeals) {
    const group = appealsByDecision.get(row.decisionId);
    if (group) group.push(row); else appealsByDecision.set(row.decisionId, [row]);
  }
  return { decisions, evidenceByEvent, appealsByDecision };
}
