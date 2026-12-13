import { sesijaSada } from '../store/sesija';
import { supabaseKlijent } from './supabaseClient';
import { readOwnedResult } from './serverReceipt';
import { decodeHomeAgreementsSummary, type HomeAgreementsSummary } from './homeAgreementsContract';

const errors = {
  AUTH_REQUIRED: 'Prijavite se da otvorite svoj pregled.',
  ACCOUNT_NOT_OPEN: 'Pregled naloga trenutno nije dostupan.',
  ACCOUNT_CLOSING: 'Nalog je u postupku zatvaranja.',
} as const;

/** One bounded Home summary; full Dogovori history is read only by its own screen. */
export const homeAgreementsClientService = {
  async summary(options: { signal?: AbortSignal } = {}): Promise<HomeAgreementsSummary> {
    const session = sesijaSada(), account = { accountId: session.user?.id ?? '', accountRevision: session.accountRevision };
    const result = await readOwnedResult({ account, signal: options.signal, errors,
      fallback: 'HOME_AGREEMENTS_UNAVAILABLE', invalid: 'HOME_AGREEMENTS_INVALID',
      decode: raw => decodeHomeAgreementsSummary(raw, account.accountId),
      request: signal => supabaseKlijent().rpc('rpc_home_agreements_summary_v1', {}).abortSignal(signal) });
    if (!result.ok) throw new Error(result.kod);
    return result.podatak;
  },
};
