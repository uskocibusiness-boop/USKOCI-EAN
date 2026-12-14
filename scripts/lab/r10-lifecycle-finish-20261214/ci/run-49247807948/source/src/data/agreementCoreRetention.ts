import type { AgreementCoreRetention } from '../contracts/projections';
import { positiveInteger, record, timestamp } from './serverReceipt';

/** A server receipt for content already minimized. Device time and a queued
 * cleanup job do not establish this state; each caller binds it to its own
 * completed Agreement or selected application. */
export function decodeAgreementCoreRetention(value: unknown): AgreementCoreRetention | null {
  const row = record(value);
  const keys = ['schemaVersion', 'state', 'calendarYears', 'calendarZone', 'completedAt', 'coveredSlots'] as const;
  if (!row || Object.keys(row).length !== keys.length || !keys.every(key => Object.hasOwn(row, key))
    || row.schemaVersion !== 1 || row.state !== 'MINIMIZED' || row.calendarYears !== 3 || row.calendarZone !== 'UTC'
    || !timestamp(row.completedAt) || !positiveInteger(row.coveredSlots) || row.coveredSlots > 50) return null;
  return { schemaVersion: 1, state: 'MINIMIZED', calendarYears: 3, calendarZone: 'UTC',
    completedAt: row.completedAt, coveredSlots: row.coveredSlots };
}
