import { sesijaSada } from '../store/sesija';
import { supabaseKlijent } from './supabaseClient';
import { failure, record, uuid } from './serverReceipt';
import type { Ishod } from './ports';

export type ConfirmedPinState = { state: 'PENDING'; revision: string | null } | { state: 'SETTLED' };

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
