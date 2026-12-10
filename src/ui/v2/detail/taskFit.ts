import type { DogovorProjekcija, NeedScheduleProjection } from '../../../contracts/projections';
import { calendarInstant } from '../../../lib/calendarTime';

/** A confirmed overlap warning is the only optional context shown before applying. */
export type TaskFitContext = { overlapTitle?: string | null };

/** The exact window of a task that names one (a fixed window with both ends exact, the start before the end); anything flexible has no window to overlap. */
const taskWindow = (schedule: NeedScheduleProjection | undefined): readonly [bigint, bigint] | null => {
  if (!schedule || schedule.kind !== 'FIXED_WINDOW') return null;
  const start = calendarInstant(schedule.startsAt), end = calendarInstant(schedule.endsAt);
  return start !== null && end !== null && start < end ? [start, end] : null;
};

/**
 * The title of the first agreement of mine (confirmed or waiting for the other side, with an exact accepted term) whose term overlaps the task's window, or null.
 * A finished or cancelled agreement does not hold anyone's day, an agreement without an exact term says nothing about the day, and two windows that only touch
 * (one ends when the other begins) do not overlap.
 */
export function overlappingAgreementTitle(schedule: NeedScheduleProjection | undefined,
  agreements: readonly Pick<DogovorProjekcija, 'naslov' | 'stanje' | 'tacanTermin'>[]): string | null {
  const window = taskWindow(schedule);
  if (!window) return null;
  const held = agreements.flatMap(agreement => {
    if (agreement.stanje !== 'CONFIRMED' && agreement.stanje !== 'AWAITING_REQUESTER') return [];
    const term = agreement.tacanTermin;
    if (!term) return [];
    const start = calendarInstant(term.pocetak), end = calendarInstant(term.kraj);
    return start !== null && end !== null && start < end && start < window[1] && window[0] < end && agreement.naslov.trim() ? [{ start, title: agreement.naslov.trim() }] : [];
  });
  held.sort((a, b) => (a.start < b.start ? -1 : a.start > b.start ? 1 : 0));
  return held[0]?.title ?? null;
}
