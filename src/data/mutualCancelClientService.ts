import type { Ishod } from './ports';
import { failure, positiveInteger, readReceipt, record, sameId, timestamp, uuid, type ReceiptAccount } from './serverReceipt';
import { calendarInstant } from '../lib/calendarTime';

/**
 * O-35 (owner, 06.12.2026): a Dogovor can end BY AGREEMENT. One side proposes, the other accepts or declines within 48 hours;
 * accepted, the server cancels the Dogovor through the one cancellation writer and the end does not count against reliability.
 * The server owns every rule (who may propose or answer, the window, an open proposal per Dogovor); this only carries the
 * answers and refuses one it cannot read.
 */
export type MutualCancelStatus = 'PENDING' | 'ACCEPTED' | 'DECLINED' | 'WITHDRAWN' | 'EXPIRED' | 'SUPERSEDED';
export type MutualCancelProposal = { proposalId: string; agreementId: string; agreementVersion: number; status: MutualCancelStatus; proposedByMe: boolean;
  createdAt: string; expiresAt: string; respondedAt: string | null; note: string | null };
type ProposalIdentity = Readonly<Pick<MutualCancelProposal, 'proposalId' | 'agreementId' | 'agreementVersion'>>;
export type MutualCancelState = { agreementId: string; latest: MutualCancelProposal | null; canPropose: boolean; reasonRequired: boolean };

/** The two notices the server sends about a proposal (as EXECUTION_STATE_CHANGED): they open the place where it is answered. */
export const MUTUAL_CANCEL_NOTICE_TITLES: ReadonlySet<string> = new Set(['Predlog za sporazumni prekid', 'Sporazumni prekid nije prihvaćen']);

const STATUSES: readonly MutualCancelStatus[] = ['PENDING', 'ACCEPTED', 'DECLINED', 'WITHDRAWN', 'EXPIRED', 'SUPERSEDED'];
const PROPOSAL_KEYS = ['schema', 'proposalId', 'agreementId', 'agreementVersion', 'status', 'proposedByMe', 'createdAt', 'expiresAt', 'respondedAt', 'note'];
const STATE_KEYS = ['schema', 'agreementId', 'latest', 'canPropose', 'reasonRequired', 'asOf', 'authoritative'];
// Remove this bridge after the O35 SQL readback on DEV confirms reasonRequired in every response.
// Older DEV readers lack the field; they must keep the existing reason-required behavior.
const LEGACY_STATE_KEYS = ['schema', 'agreementId', 'latest', 'canPropose', 'asOf', 'authoritative'];
const exactKeys = (row: Record<string, unknown>, keys: readonly string[]) =>
  Object.keys(row).length === keys.length && keys.every(key => Object.prototype.hasOwnProperty.call(row, key));

export const MUTUAL_CANCEL_ERRORS = Object.freeze({
  AUTH_REQUIRED: 'Prijavite se da nastavite.',
  ACCOUNT_CLOSING: 'Nalog je u postupku zatvaranja.',
  NOT_PARTY: 'Ovaj Dogovor nije Vaš.',
  AGREEMENT_NOT_ACTIVE: 'Dogovor više nije aktivan.',
  AGREEMENT_NOT_FOUND: 'Dogovor nije pronađen.',
  STALE_REVIEW_REQUIRED: 'Uslovi Dogovora su se promenili. Osvežite prikaz.',
  MUTUAL_CANCEL_NOT_ALLOWED: 'Posao je označen kao završen, pa sporazumni prekid više nije moguć.',
  MUTUAL_CANCEL_UNAVAILABLE: 'Sporazumni prekid sada nije moguć. Dogovor možete otkazati sami.',
  MUTUAL_CANCEL_PENDING: 'Već postoji predlog za sporazumni prekid.',
  MUTUAL_CANCEL_KEY_REUSED: 'Zahtev je već iskorišćen. Osvežite prikaz.',
  MUTUAL_CANCEL_NOT_FOUND: 'Predlog nije pronađen.',
  NOT_RESPONDER: 'Na svoj predlog ne možete odgovoriti.',
  NOT_PROPOSER: 'Samo predlagač može povući predlog.',
  NOTE_TOO_LONG: 'Napomena može imati najviše 500 znakova.',
  INVALID_MUTUAL_CANCEL: 'Zahtev nije ispravan.',
});
/** Refusals that change nothing on the server: the screen says them and stays as it was. */
export const MUTUAL_CANCEL_REFUSALS: ReadonlySet<string> = new Set(Object.keys(MUTUAL_CANCEL_ERRORS));

export function decodeMutualCancelProposal(raw: unknown, agreementId?: string): MutualCancelProposal | null {
  const row = record(raw);
  if (!row || !exactKeys(row, PROPOSAL_KEYS) || row.schema !== 'MUTUAL_CANCEL_V1' || !uuid(row.proposalId) || !uuid(row.agreementId)
    || (agreementId !== undefined && !sameId(row.agreementId, agreementId))
    || !positiveInteger(row.agreementVersion) || !STATUSES.includes(row.status as MutualCancelStatus) || typeof row.proposedByMe !== 'boolean'
    || !timestamp(row.createdAt) || !timestamp(row.expiresAt) || (row.respondedAt !== null && !timestamp(row.respondedAt))
    || (row.note !== null && (typeof row.note !== 'string' || !row.note.trim() || Array.from(row.note).length > 500))) return null;
  const created = calendarInstant(row.createdAt)!, expires = calendarInstant(row.expiresAt)!;
  const responded = row.respondedAt === null ? null : calendarInstant(row.respondedAt)!;
  // PostgreSQL stores exact instants, including microseconds. Lazy expiry and
  // supersession may be observed without a persisted answer time.
  if (expires - created !== 172800000000n || (responded !== null && responded < created)) return null;
  // An answered proposal has its answer's time; an open one has none.
  if ((row.status === 'PENDING') !== (row.respondedAt === null) && row.status !== 'EXPIRED' && row.status !== 'SUPERSEDED') return null;
  return { proposalId: row.proposalId, agreementId: row.agreementId, agreementVersion: row.agreementVersion, status: row.status as MutualCancelStatus, proposedByMe: row.proposedByMe,
    createdAt: row.createdAt, expiresAt: row.expiresAt, respondedAt: row.respondedAt as string | null, note: (row.note as string | null)?.trim() ?? null };
}

export function decodeMutualCancelState(raw: unknown, agreementId: string): MutualCancelState | null {
  const row = record(raw);
  if (!row || (!exactKeys(row, STATE_KEYS) && !exactKeys(row, LEGACY_STATE_KEYS))
    || row.schema !== 'AGREEMENT_MUTUAL_CANCEL_V1' || row.authoritative !== true
    || !sameId(row.agreementId, agreementId) || typeof row.canPropose !== 'boolean'
    || (row.reasonRequired !== undefined && typeof row.reasonRequired !== 'boolean') || !timestamp(row.asOf)) return null;
  const latest = row.latest === null ? null : decodeMutualCancelProposal(row.latest, agreementId);
  if (row.latest !== null && !latest) return null;
  // One open proposal at a time: while one waits, nobody proposes another.
  if (latest?.status === 'PENDING' && row.canPropose) return null;
  return { agreementId: row.agreementId as string, latest, canPropose: row.canPropose, reasonRequired: row.reasonRequired ?? true };
}

const common = { errors: MUTUAL_CANCEL_ERRORS, invalid: 'MUTUAL_CANCEL_INVALID' };

export const mutualCancelService = {
  /** Null when the Dogovor is not the caller's (the server says nothing about it). */
  async read(agreementId: string, account?: ReceiptAccount): Promise<Ishod<MutualCancelState | null>> {
    if (!uuid(agreementId)) return failure('INVALID_MUTUAL_CANCEL', MUTUAL_CANCEL_ERRORS.INVALID_MUTUAL_CANCEL);
    const result = await readReceipt({ ...common, account, rpc: 'rpc_agreement_mutual_cancel_v1', args: { p_agreement_id: agreementId },
      fallback: 'MUTUAL_CANCEL_READ_FAILED', decode: raw => {
        if (raw === null) return { state: null };
        const state = decodeMutualCancelState(raw, agreementId);
        return state ? { state } : null;
      } });
    return result.ok ? { ok: true, podatak: result.podatak.state } : result;
  },
  propose(input: { agreementId: string; termsVersion: number; note: string; clientRequestId: string }, account?: ReceiptAccount): Promise<Ishod<MutualCancelProposal>> {
    const { agreementId, termsVersion, clientRequestId, note: rawNote } = input;
    if (typeof rawNote !== 'string' || !uuid(agreementId) || !uuid(clientRequestId) || !positiveInteger(termsVersion))
      return Promise.resolve(failure('INVALID_MUTUAL_CANCEL', MUTUAL_CANCEL_ERRORS.INVALID_MUTUAL_CANCEL));
    const note = rawNote.trim();
    if (Array.from(note).length > 500) return Promise.resolve(failure('NOTE_TOO_LONG', MUTUAL_CANCEL_ERRORS.NOTE_TOO_LONG));
    return readReceipt({ ...common, account, write: true, rpc: 'rpc_propose_mutual_cancel_v1', fallback: 'MUTUAL_CANCEL_UNCONFIRMED',
      args: { p_agreement_id: agreementId, p_expected_terms_version: termsVersion, p_note: note || null, p_client_request_id: clientRequestId },
      decode: raw => { const row = record(raw), p = decodeMutualCancelProposal(raw, agreementId);
        return p && p.proposedByMe && row?.agreementVersion === termsVersion && p.note === (note || null) ? p : null; } });
  },
  respond(identity: ProposalIdentity, accept: boolean, account?: ReceiptAccount): Promise<Ishod<MutualCancelProposal>> {
    const { proposalId, agreementId, agreementVersion } = identity;
    if (!uuid(proposalId) || !uuid(agreementId) || !positiveInteger(agreementVersion) || typeof accept !== 'boolean') return Promise.resolve(failure('INVALID_MUTUAL_CANCEL', MUTUAL_CANCEL_ERRORS.INVALID_MUTUAL_CANCEL));
    return readReceipt({ ...common, account, write: true, rpc: 'rpc_respond_mutual_cancel_v1', fallback: 'MUTUAL_CANCEL_UNCONFIRMED',
      args: { p_proposal_id: proposalId, p_accept: accept },
      decode: raw => { const p = decodeMutualCancelProposal(raw, agreementId); return p && sameId(p.proposalId, proposalId) && p.agreementVersion === agreementVersion && !p.proposedByMe && p.status !== 'PENDING' ? p : null; } });
  },
  withdraw(identity: ProposalIdentity, account?: ReceiptAccount): Promise<Ishod<MutualCancelProposal>> {
    const { proposalId, agreementId, agreementVersion } = identity;
    if (!uuid(proposalId) || !uuid(agreementId) || !positiveInteger(agreementVersion)) return Promise.resolve(failure('INVALID_MUTUAL_CANCEL', MUTUAL_CANCEL_ERRORS.INVALID_MUTUAL_CANCEL));
    return readReceipt({ ...common, account, write: true, rpc: 'rpc_withdraw_mutual_cancel_v1', fallback: 'MUTUAL_CANCEL_UNCONFIRMED',
      args: { p_proposal_id: proposalId },
      decode: raw => { const p = decodeMutualCancelProposal(raw, agreementId); return p && sameId(p.proposalId, proposalId) && p.agreementVersion === agreementVersion && p.proposedByMe && p.status !== 'PENDING' ? p : null; } });
  },
};
