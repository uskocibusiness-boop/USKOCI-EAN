import type { Ishod } from './ports';
import { failure, positiveInteger, readReceipt, record, sameId, uuid, type ReceiptAccount } from './serverReceipt';

/** The task owner declines one application (swipe left on the task's Dogovor screen, owner 22.11.2026).
 * Server: rpc_decline_response (DEV migration 20261122162908). A repeated request with the same id replays. */
export type DeclineCommand = { prijavaId: string; potrebaRevizija: number; verzija: number; clientRequestId: string };

const MESSAGES: Readonly<Record<string, string>> = {
  AUTH_REQUIRED: 'Prijavite se da nastavite.',
  ACCOUNT_CLOSING: 'Ovo nije dostupno dok se Vaš nalog zatvara.',
  NOT_REQUESTER: 'Prijave odbija samo osoba koja je objavila zadatak.',
  RESPONSE_NOT_FOUND: 'Prijava više nije dostupna.',
  NEED_NOT_FOUND: 'Zadatak više nije dostupan.',
  RESPONSE_ALREADY_SELECTED: 'Ova prijava je već izabrana. Pogledajte Dogovorene.',
  APPLICATION_WITHDRAWN_FINAL: 'Radnik je već povukao ovu prijavu.',
  RESPONSE_NOT_DECLINABLE: 'Ova prijava više ne može da se odbije.',
  STALE_REVIEW_REQUIRED: 'Zadatak ili prijava su se promenili. Osvežite prijave pa pokušajte ponovo.',
  IDEMPOTENCY_KEY_REUSED: 'Zadatak ili prijava su se promenili. Osvežite prijave pa pokušajte ponovo.',
};

export async function declineApplication(k: DeclineCommand, account?: ReceiptAccount): Promise<Ishod<{ status: 'NOT_SELECTED' }>> {
  const { prijavaId, potrebaRevizija, verzija, clientRequestId } = k;
  if (!uuid(prijavaId) || !positiveInteger(potrebaRevizija) || !positiveInteger(verzija)
    || typeof clientRequestId !== 'string' || clientRequestId.trim().length < 8 || clientRequestId.length > 200) return failure('DECLINE_INVALID', 'Osvežite prijave pa pokušajte ponovo.');
  return readReceipt({ account, write: true, errors: MESSAGES, fallback: 'DECLINE_UNCONFIRMED', invalid: 'DECLINE_UNCONFIRMED',
    rpc: 'rpc_decline_response',
    args: { p_response_id: prijavaId, p_need_revision: potrebaRevizija, p_response_version: verzija, p_client_request_id: clientRequestId },
    decode: raw => {
      const receipt = record(raw);
      return receipt?.authoritative === true && receipt.status === 'NOT_SELECTED' && sameId(receipt.responseId, prijavaId)
        ? { status: 'NOT_SELECTED' as const } : null;
    },
  });
}
