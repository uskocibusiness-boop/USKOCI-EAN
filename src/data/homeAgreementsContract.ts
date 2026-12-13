import { calendarInstant } from '../lib/calendarTime';
import { positiveInteger, record, sameId, timestamp, uuid } from './serverReceipt';

export type HomeNextAgreement = {
  id: string; needId: string; version: number; title: string; role: 'narucilac' | 'uskocer';
  counterpartProfileId: string; counterpartName: string | null; startAt: string; endAt: string | null;
};
export type HomeAgreementsSummary = {
  schemaVersion: 2; accountId: string; asOf: string;
  counts: { hasAny: boolean; active: number; upcoming: number; withoutExactTerm: number; awaitingFinish: number; remainingThisWeek: number };
  next: HomeNextAgreement | null;
  ratings: { due: number; agreementId: string | null };
};
const keys = (value: Record<string, unknown>, names: readonly string[]) =>
  Object.keys(value).length === names.length && names.every(name => Object.hasOwn(value, name));
const count = (value: unknown): value is number => Number.isSafeInteger(value) && (value as number) >= 0;

/** Counts and featured row come from one statement over all my Agreements.
 * A first ACTIVE page cannot manufacture this contract. Private terms, addresses
 * and phones are intentionally absent from this Home-only projection. */
export function decodeHomeAgreementsSummary(raw: unknown, accountId: string): HomeAgreementsSummary | null {
  const data = record(raw), c = record(data?.counts), ratings = record(data?.ratings);
  if (!uuid(accountId) || !data || !keys(data, ['schemaVersion', 'accountId', 'asOf', 'counts', 'next', 'ratings'])
    || data.schemaVersion !== 2 || !sameId(data.accountId, accountId) || !timestamp(data.asOf)
    || !c || !keys(c, ['hasAny', 'active', 'upcoming', 'withoutExactTerm', 'awaitingFinish', 'remainingThisWeek'])
    || typeof c.hasAny !== 'boolean' || !['active', 'upcoming', 'withoutExactTerm', 'awaitingFinish', 'remainingThisWeek'].every(key => count(c[key]))
    || !ratings || !keys(ratings, ['due', 'agreementId']) || !count(ratings.due)
    || (ratings.due === 1 ? !uuid(ratings.agreementId) : ratings.agreementId !== null)) return null;
  const counts = c as HomeAgreementsSummary['counts'];
  if (counts.upcoming > counts.active || counts.withoutExactTerm + counts.awaitingFinish > counts.active
    || counts.upcoming + counts.awaitingFinish > counts.active || counts.remainingThisWeek > Math.max(0, counts.upcoming - 1)
    || !counts.hasAny && (counts.active > 0 || ratings.due > 0)) return null;

  let next: HomeNextAgreement | null = null;
  if (data.next !== null) {
    const row = record(data.next);
    if (!row || !keys(row, ['id', 'needId', 'version', 'title', 'role', 'counterpartProfileId', 'counterpartName', 'startAt', 'endAt'])
      || !uuid(row.id) || !uuid(row.needId) || !positiveInteger(row.version) || typeof row.title !== 'string'
      || !['narucilac', 'uskocer'].includes(row.role as string) || !uuid(row.counterpartProfileId)
      || !(row.counterpartName === null || typeof row.counterpartName === 'string')
      || !timestamp(row.startAt) || !(row.endAt === null || timestamp(row.endAt))) return null;
    const start = calendarInstant(row.startAt)!, end = row.endAt === null ? null : calendarInstant(row.endAt)!;
    if (end === null ? start < calendarInstant(data.asOf)! : end <= start || end <= calendarInstant(data.asOf)!) return null;
    next = { ...row } as HomeNextAgreement;
  }
  if ((next === null) !== (counts.upcoming === 0)) return null;

  return { schemaVersion: 2, accountId: data.accountId, asOf: data.asOf, counts: { ...counts }, next,
    ratings: { due: ratings.due, agreementId: ratings.agreementId as string | null } };
}
