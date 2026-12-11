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

export type ConfirmedPinState = { state: 'PENDING'; revision: string | null } | { state: 'SETTLED' } | { state: 'LEGACY' };

/** Read the SQL-owned pending marker before preparing a signed task review. */
export async function readConfirmedPinState(conversationId: string): Promise<Ishod<ConfirmedPinState>> {
  if (!uuid(conversationId)) return failure('PIN_EVENT_INVALID', 'Ponovo otvorite potvrđeno mesto.');
  const owner = sesijaSada();
  if (!owner.user?.id) return failure('AUTH_REQUIRED', 'Prijavite se da nastavite.');
  const accountId = owner.user.id, revision = owner.accountRevision;
  const abort = new AbortController(), timer = setTimeout(() => abort.abort(), 12_000);
  try {
    const request = supabaseKlijent().rpc('rpc_get_ai_confirmed_pin_state', { p_conversation_id: conversationId });
    const result = await request.abortSignal(abort.signal);
    if (sesijaSada().user?.id !== accountId || sesijaSada().accountRevision !== revision)
      return failure('PIN_EVENT_OWNER_CHANGED', 'Nalog se promenio. Učitajte razgovor ponovo.');
    // Remove this compatibility bridge after the pin SQL package is applied
    // and its owner-read RPC has been read back on DEV.
    if (result.error?.code === 'PGRST202') return { ok: true, podatak: { state: 'LEGACY' } };
    if (result.error || abort.signal.aborted) return failure('PIN_EVENT_READ_FAILED', 'Stanje potvrđenog mesta nije dostupno. Proverite vezu.');
    const value = record(result.data);
    if (value?.state === 'SETTLED' && Object.keys(value).length === 1)
      return { ok: true, podatak: { state: 'SETTLED' } };
    if (value?.state === 'PENDING' && Object.keys(value).length === 2
      && (value.revision === null || typeof value.revision === 'string' && /^[0-9a-f]{64}$/.test(value.revision)))
      return { ok: true, podatak: { state: 'PENDING', revision: value.revision as string | null } };
    return failure('PIN_EVENT_INVALID_RESPONSE', 'Stanje potvrđenog mesta nije ispravno. Proverite ga ponovo.');
  } catch { return failure('PIN_EVENT_READ_FAILED', 'Stanje potvrđenog mesta nije dostupno. Proverite vezu.'); }
  finally { clearTimeout(timer); }
}
