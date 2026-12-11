import { sesijaSada } from '../store/sesija';
import { supabaseKlijent } from './supabaseClient';
import { failure, readOwnedResult, record, uuid } from './serverReceipt';
import type { Ishod } from './ports';

/** The durable pin save is already complete. This call asks Gemini to acknowledge that exact saved revision. */
export async function confirmSavedPin(conversationId: string, locationRevision: string): Promise<Ishod<{ assistantMessageId: string }>> {
  if (!uuid(conversationId) || !/^[0-9a-f]{64}$/.test(locationRevision))
    return failure('PIN_EVENT_INVALID', 'Ponovo otvorite potvrđeno mesto.');
  const owner = sesijaSada();
  if (!owner.user?.id) return failure('AUTH_REQUIRED', 'Prijavite se da nastavite.');
  const account = { accountId: owner.user.id, accountRevision: owner.accountRevision };
  return readOwnedResult({ account, write: true, timeoutMs: 30_000, errors: {},
    fallback: 'PIN_EVENT_UNCONFIRMED', invalid: 'PIN_EVENT_INVALID_RESPONSE', request: signal =>
      supabaseKlijent().functions.invoke('uskoci-ai-interview', { body: { mode: 'confirmedPin', conversationId, locationRevision },
        headers: { Accept: 'application/json' }, signal }),
    decode: raw => {
      const value = record(raw);
      return value?.state === 'DONE' && value.authoritative === true && uuid(value.assistantMessageId)
        ? { assistantMessageId: value.assistantMessageId } : null;
    },
  });
}
