import type { AiTaskPublicationCommand, AiTaskReviewEnvelope } from './aiTaskReviewClientService';
import { positiveInteger, sameId, uuid, type ReceiptAccount } from './serverReceipt';
import { sesijaSada } from '../store/sesija';

/** A confirmed publication lands on its own task overview after the authoritative readback. */
export function confirmedPublicationRoute(input: {
  review: AiTaskReviewEnvelope; command: AiTaskPublicationCommand; publishedReadback: boolean;
}, owner: ReceiptAccount) {
  const session = sesijaSada();
  if (session.user?.id !== owner.accountId || session.accountRevision !== owner.accountRevision
    || input.review.accountId !== owner.accountId || !input.publishedReadback
    || input.command.authoritative !== true || input.command.state !== 'PUBLISHED'
    || !sameId(input.command.reviewId, input.review.reviewId)
    || !uuid(input.command.needId) || !positiveInteger(input.command.needRevision)) return null;
  return { pathname: '/potrebe/[id]/pregled', params: { id: input.command.needId } } as const;
}
