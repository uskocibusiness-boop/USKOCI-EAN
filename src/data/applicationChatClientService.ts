import type { Ishod } from './ports';
import { sesijaSada } from '../store/sesija';
import { supabaseKlijent } from './supabaseClient';
import { failure, readOwnedResult, readReceipt, record, sameId, timestamp, uuid } from './serverReceipt';
import { noviUuidZahtevId } from '../lib/idempotencija';

/**
 * Messages before a Dogovor (owner, 16.12.2026): the task owner writes to a person who applied, who may then answer.
 * The server enforces who may write; the app only shows what the server allows (`canWrite`, `open`).
 */
export type ApplicationChatMessage = Readonly<{ id: string; mine: boolean; body: string; createdAt: string; read: boolean }>;
export type ApplicationChat = Readonly<{ responseId: string; needId: string; role: 'REQUESTER' | 'WORKER'; open: boolean;
  moved: boolean; agreementId: string | null; taskTitle: string | null; otherName: string | null; canWrite: boolean; messages: readonly ApplicationChatMessage[] }>;

const ERRORS: Readonly<Record<string, string>> = {
  AUTH_REQUIRED: 'Prijavite se da nastavite.', NOT_PARTY: 'Ovaj razgovor nije dostupan.',
  REQUESTER_STARTS: 'Razgovor započinje naručilac. Odgovorićete kada Vam piše.',
  CHAT_CLOSED: 'Prijava više nije aktivna, pa razgovor nije moguć.',
  CHAT_MOVED_TO_AGREEMENT: 'Dogovor je nastao. Nastavite razgovor u Dogovoru.',
  INTERACTION_BLOCKED: 'Razgovor sa ovom osobom nije moguć.',
  MESSAGE_REQUIRED: 'Unesite poruku.', MESSAGE_TOO_LONG: 'Poruka može imati najviše 2.000 znakova.',
};

function account() {
  const s = sesijaSada();
  return s.user?.id ? { accountId: s.user.id, accountRevision: s.accountRevision } : null;
}

function decode(raw: unknown, responseId: string): ApplicationChat | null {
  const v = record(raw);
  if (!v || !sameId(v.responseId, responseId) || !uuid(v.needId) || (v.role !== 'REQUESTER' && v.role !== 'WORKER')
    || typeof v.open !== 'boolean' || typeof v.moved !== 'boolean' || typeof v.canWrite !== 'boolean' || !Array.isArray(v.messages)) return null;
  const messages: ApplicationChatMessage[] = [];
  for (const item of v.messages) {
    const m = record(item);
    if (!m || !uuid(m.id) || typeof m.mine !== 'boolean' || typeof m.body !== 'string' || !timestamp(m.createdAt) || typeof m.read !== 'boolean') return null;
    messages.push({ id: m.id, mine: m.mine, body: m.body, createdAt: m.createdAt, read: m.read });
  }
  const agreementId = uuid(v.agreementId) ? v.agreementId.toLowerCase() : null;
  const text = (x: unknown) => typeof x === 'string' && x.trim() ? x.trim() : null;
  return { responseId, needId: v.needId, role: v.role, open: v.open, moved: v.moved, agreementId,
    taskTitle: text(v.taskTitle), otherName: text(v.otherName), canWrite: v.canWrite, messages };
}

export const applicationChatClientService = {
  read(responseId: string, signal?: AbortSignal): Promise<Ishod<ApplicationChat>> {
    const owner = account();
    if (!owner) return Promise.resolve(failure('AUTH_REQUIRED', ERRORS.AUTH_REQUIRED));
    if (!uuid(responseId)) return Promise.resolve(failure('NOT_PARTY', ERRORS.NOT_PARTY));
    return readReceipt({ account: owner, signal, rpc: 'rpc_list_application_messages_v1', args: { p_response_id: responseId },
      errors: ERRORS, fallback: 'APPLICATION_CHAT_UNAVAILABLE', invalid: 'APPLICATION_CHAT_INVALID',
      decode: raw => decode(raw, responseId) });
  },
  send(responseId: string, body: string, clientMessageId = noviUuidZahtevId()): Promise<Ishod<{ messageId: string }>> {
    const owner = account();
    if (!owner) return Promise.resolve(failure('AUTH_REQUIRED', ERRORS.AUTH_REQUIRED));
    const text = body.trim();
    if (!text) return Promise.resolve(failure('MESSAGE_REQUIRED', ERRORS.MESSAGE_REQUIRED));
    if (Array.from(text).length > 2000) return Promise.resolve(failure('MESSAGE_TOO_LONG', ERRORS.MESSAGE_TOO_LONG));
    return readOwnedResult({ account: owner, write: true, errors: ERRORS, fallback: 'APPLICATION_CHAT_SEND_UNCONFIRMED',
      invalid: 'APPLICATION_CHAT_INVALID',
      request: () => supabaseKlijent().rpc('rpc_send_application_message_v1',
        { p_response_id: responseId, p_body: text, p_client_message_id: clientMessageId }),
      decode: raw => { const v = record(raw); return v && uuid(v.messageId) ? { messageId: v.messageId } : null; } });
  },
};

/** Inbox routing: a MESSAGE_RECEIVED event about an application names the application itself. RLS limits the read to own events. */
export async function applicationMessageTargetOf(eventId: string, accountId: string, signal: AbortSignal)
  : Promise<{ kind: 'APPLICATION_MESSAGE'; id: string; eventId: string; role: 'REQUESTER' | 'WORKER' } | null> {
  const own = await supabaseKlijent().from('user_activity_events').select('entity_type,entity_id,recipient_role')
    .eq('id', eventId.toLowerCase()).eq('recipient_user_id', accountId).abortSignal(signal).maybeSingle();
  return own.data?.entity_type === 'RESPONSE' && typeof own.data.entity_id === 'string'
    ? { kind: 'APPLICATION_MESSAGE', id: own.data.entity_id, eventId, role: own.data.recipient_role === 'REQUESTER' ? 'REQUESTER' : 'WORKER' }
    : null;
}
