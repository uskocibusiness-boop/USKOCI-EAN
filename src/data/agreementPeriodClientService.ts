import type { Ishod } from './ports';
import { failure, readReceipt, record, sameId, timestamp, uuid, type ReceiptAccount } from './serverReceipt';
import { calendarInstant } from '../lib/calendarTime';

/**
 * My own working period on one Dogovor (owner, 25.11.2026): a day and from–to, half or whole day, marked by each side for
 * itself. Private to me, it fills my schedule; an overlap with another of my periods only warns. Server:
 * rpc_set_my_agreement_period / rpc_clear_my_agreement_period / rpc_get_my_agreement_periods (DEV 20261125231234).
 */
export type AgreementPeriod = { agreementId: string; startsAt: string; endsAt: string };
export type AgreementPeriodSaved = AgreementPeriod & { overlaps: string[] };

const MESSAGES: Readonly<Record<string, string>> = {
  AUTH_REQUIRED: 'Prijavite se da nastavite.',
  ACCOUNT_CLOSING: 'Ovo nije dostupno dok se Vaš nalog zatvara.',
  PERIOD_INVALID: 'Kraj mora biti posle početka, najviše 14 dana kasnije.',
  AGREEMENT_NOT_FOUND: 'Dogovor više nije dostupan.',
  AGREEMENT_NOT_ACTIVE: 'Ovaj Dogovor je završen.',
};
const DAY_US = 86_400_000_000n;
const exactInstant = (value: unknown, expected: string) => {
  const instant = calendarInstant(value);
  return instant !== null && instant === calendarInstant(expected);
};
function validRange(start: Date, end: Date, maxDays: number): boolean {
  const a = start.getTime(), b = end.getTime();
  return Number.isFinite(a) && Number.isFinite(b) && b > a && b - a <= maxDays * 86_400_000;
}
function distinctIds(value: unknown): value is string[] {
  return Array.isArray(value) && value.every(uuid)
    && new Set(value.map(id => id.toLowerCase())).size === value.length;
}

export async function setMyAgreementPeriod(agreementId: string, startsAt: Date, endsAt: Date, account?: ReceiptAccount): Promise<Ishod<AgreementPeriodSaved>> {
  if (!uuid(agreementId) || !validRange(startsAt, endsAt, 14)) return failure('PERIOD_INVALID', MESSAGES.PERIOD_INVALID);
  const start = startsAt.toISOString(), end = endsAt.toISOString();
  return readReceipt<AgreementPeriodSaved>({
    account, rpc: 'rpc_set_my_agreement_period', args: { p_agreement_id: agreementId, p_starts_at: start, p_ends_at: end },
    write: true, errors: MESSAGES, fallback: 'PERIOD_UNCONFIRMED', invalid: 'PERIOD_UNCONFIRMED',
    decode: raw => {
      const r = record(raw);
      if (!r || r.authoritative !== true || !sameId(r.agreementId, agreementId)
        || !timestamp(r.startsAt) || !timestamp(r.endsAt)
        || !exactInstant(r.startsAt, start) || !exactInstant(r.endsAt, end)
        || !distinctIds(r.overlaps) || r.overlaps.some(id => sameId(id, agreementId))) return null;
      return { agreementId, startsAt: r.startsAt, endsAt: r.endsAt, overlaps: [...r.overlaps] };
    },
  });
}

export async function clearMyAgreementPeriod(agreementId: string, account?: ReceiptAccount): Promise<Ishod<true>> {
  if (!uuid(agreementId)) return failure('PERIOD_INVALID', MESSAGES.PERIOD_INVALID);
  return readReceipt<true>({
    account, rpc: 'rpc_clear_my_agreement_period', args: { p_agreement_id: agreementId },
    write: true, errors: MESSAGES, fallback: 'PERIOD_UNCONFIRMED', invalid: 'PERIOD_UNCONFIRMED',
    decode: raw => {
      const r = record(raw);
      return r?.authoritative === true && sameId(r.agreementId, agreementId) && r.cleared === true ? true : null;
    },
  });
}

export async function readMyAgreementPeriods(from: Date, to: Date, signal?: AbortSignal, account?: ReceiptAccount): Promise<Ishod<AgreementPeriod[]>> {
  if (!validRange(from, to, 800)) return failure('PERIODS_UNAVAILABLE', 'Vaša vremena trenutno nisu učitana.');
  const start = from.toISOString(), end = to.toISOString();
  const rangeStart = calendarInstant(start)!, rangeEnd = calendarInstant(end)!;
  return readReceipt<AgreementPeriod[]>({
    account, signal, rpc: 'rpc_get_my_agreement_periods', args: { p_from: start, p_to: end },
    errors: MESSAGES, fallback: 'PERIODS_UNAVAILABLE', invalid: 'PERIODS_UNAVAILABLE',
    decode: raw => {
      const r = record(raw);
      if (!r || r.authoritative !== true || !exactInstant(r.from, start) || !exactInstant(r.to, end) || !Array.isArray(r.periods)) return null;
      const seen = new Set<string>(), periods: AgreementPeriod[] = [];
      for (const entry of r.periods) {
        const p = record(entry);
        if (!p || !uuid(p.agreementId) || !timestamp(p.startsAt) || !timestamp(p.endsAt)) return null;
        const a = calendarInstant(p.startsAt)!, b = calendarInstant(p.endsAt)!;
        const id = p.agreementId.toLowerCase();
        if (seen.has(id) || b <= a || b - a > 14n * DAY_US || a >= rangeEnd || b <= rangeStart) return null;
        seen.add(id);
        periods.push({ agreementId: p.agreementId, startsAt: p.startsAt, endsAt: p.endsAt });
      }
      return periods;
    },
  });
}
