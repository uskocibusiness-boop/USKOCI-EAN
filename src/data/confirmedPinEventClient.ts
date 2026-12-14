import { sesijaSada } from '../store/sesija';
import { supabaseKlijent } from './supabaseClient';
import { failure, readOwnedResult, record, uuid } from './serverReceipt';
import type { Ishod } from './ports';
import storage from './appStorage';
import { noviUuidZahtevId } from '../lib/idempotencija';

type PinOutcome = Ishod<{ assistantMessageId: string }>;
const flights = new Map<string, Promise<PinOutcome>>();

/** The durable pin save is already complete. This call asks Gemini to acknowledge that exact saved revision. */
export async function confirmSavedPin(conversationId: string, locationRevision: string,
  options?: { retry: true }): Promise<PinOutcome> {
  if (!uuid(conversationId) || !/^[0-9a-f]{64}$/.test(locationRevision))
    return failure('PIN_EVENT_INVALID', 'Ponovo otvorite potvrđeno mesto.');
  const owner = sesijaSada();
  if (!owner.user?.id) return failure('AUTH_REQUIRED', 'Prijavite se da nastavite.');
  const account = { accountId: owner.user.id, accountRevision: owner.accountRevision };
  const key = `uskoci.ai.pin.intent.v1.${account.accountId}:${conversationId}`;
  // Share an in-flight attempt even if a retained UI callback is tapped twice.
  const flight = flights.get(key);
  if (flight) return flight;
  const current = () => sesijaSada().user?.id === account.accountId && sesijaSada().accountRevision === account.accountRevision;
  const run = Promise.resolve().then(async (): Promise<PinOutcome> => {
    try {
      const raw = await storage.getItem(key);
      if (!current()) return failure('AUTH_ACCOUNT_CHANGED', 'Nalog je promenjen. Ponovo otvorite razgovor.');
      let saved: Record<string, unknown> | null = null;
      try { saved = raw === null ? null : record(JSON.parse(raw)); }
      catch { /* An explicit retry may replace corrupt opaque local identity. */ }
      if (raw !== null && (!saved || Object.keys(saved).length !== 2
        || typeof saved.revision !== 'string' || !/^[0-9a-f]{64}$/.test(saved.revision) || !uuid(saved.clientRequestId)) && !options?.retry)
        return failure('PIN_EVENT_INTENT_INVALID', 'Sačuvani pokušaj nije dostupan. Ponovo otvorite razgovor.');
      let clientRequestId = saved?.revision === locationRevision ? saved.clientRequestId as string : undefined;
      if (options?.retry) {
        clientRequestId = noviUuidZahtevId();
        const encoded = JSON.stringify({ revision: locationRevision, clientRequestId });
        // Persist before dispatch. Reload/refresh must reuse the same operation
        // after a lost response, never silently reserve another paid attempt.
        await storage.setItem(key, encoded);
        if (await storage.getItem(key) !== encoded) throw new Error('PIN_INTENT_NOT_SAVED');
      }
      if (!current()) return failure('AUTH_ACCOUNT_CHANGED', 'Nalog je promenjen. Ponovo otvorite razgovor.');
      const result = await readOwnedResult({ account, write: true, timeoutMs: 30_000, errors: {},
        fallback: 'PIN_EVENT_UNCONFIRMED', invalid: 'PIN_EVENT_INVALID_RESPONSE', request: signal =>
          supabaseKlijent().functions.invoke('uskoci-ai-interview', { body: { mode: 'confirmedPin', conversationId, locationRevision,
            ...(clientRequestId ? { clientRequestId } : {}) },
            headers: { Accept: 'application/json' }, signal }),
        decode: raw => {
          const value = record(raw);
          return value?.state === 'DONE' && value.authoritative === true && uuid(value.assistantMessageId)
            ? { assistantMessageId: value.assistantMessageId } : null;
        },
      });
      if (result.ok && current()) await storage.removeItem(key);
      return result;
    } catch { return failure('PIN_EVENT_UNCONFIRMED', 'Usklađivanje teksta nije potvrđeno. Proverite stanje ili pokušajte ponovo.'); }
  });
  flights.set(key, run);
  try { return await run; }
  finally { if (flights.get(key) === run) flights.delete(key); }
}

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
