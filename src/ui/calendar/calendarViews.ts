import { dogovora } from '../system/plural';
import { ROLE_REQUESTER, ROLE_WORKER } from './agenda';
import { civilDay, dayHeading, shiftDate, weekdayOf, weekDates, weekLabel } from './calendarPresentation';
import { addMonthsToDay, monthName } from './months';
import type { PlannerEntry } from './planner';

/**
 * What the three views of Raspored (Mesec, Nedelja, Dan) decide, as plain functions (owner, 8 Oct 2026: "prikaz kalendara ... da ima
 * pregled celog meseca, nedelje, dana"): which day a step lands on, what the period is called, which dots a day carries, how a day is
 * said to a screen reader, and where the Dogovori of one day stand on its hours. No React and no native module, so everything the
 * screen decides can be read and tested without drawing it.
 *
 * A day is a day of Serbian time, and so is every clock on it (`serbianDays.ts`). Nothing here is invented: a Dogovor stands on the
 * hours only by the exact instants the read gave it, and a Dogovor with one bound is drawn with the one bound it has.
 */

export type CalendarView = 'month' | 'week' | 'day';
/** V17 opens on the week; month and day remain explicit views of the same planner. */
export const CALENDAR_VIEWS: readonly { key: CalendarView; label: string }[] = [
  { key: 'week', label: 'Nedelja' }, { key: 'month', label: 'Mesec' }, { key: 'day', label: 'Dan' },
];

/* ------------------------------------------------------------------------------------------------------------------ */
/* Stepping and naming a period                                                                                         */
/* ------------------------------------------------------------------------------------------------------------------ */

/** The day a swipe or an arrow lands on: the same day of the next month (the last one when it has none), seven days, or one day. */
export function stepDay(view: CalendarView, selected: string, step: -1 | 1): string {
  return view === 'month' ? addMonthsToDay(selected, step) : shiftDate(selected, view === 'week' ? 7 * step : step);
}

/** What the two arrows are called, for a screen reader (and the tests): they name the period they step by. */
export function stepLabels(view: CalendarView): { previous: string; next: string } {
  if (view === 'month') return { previous: 'Prethodni mesec', next: 'Sledeći mesec' };
  if (view === 'week') return { previous: 'Prethodna nedelja', next: 'Sledeća nedelja' };
  return { previous: 'Prethodni dan', next: 'Sledeći dan' };
}

/** The heading of a day in a list: "Subota, 10. okt"; today is "Danas, četvrtak 8. okt". */
export function dayLabel(day: string, today: string, now?: Date): string {
  return day === today ? `Danas, ${weekdayOf(day).name.toLowerCase()} ${civilDay(day, now)}` : dayHeading(day, now);
}

/** What the period is called over the grid: "Oktobar 2026", "5–11. okt", "Subota, 10. okt". */
export function periodTitle(view: CalendarView, selected: string, today: string, now?: Date): string {
  if (view === 'month') return monthName(selected.slice(0, 7));
  if (view === 'week') return weekLabel(weekDates(selected), now);
  return dayLabel(selected, today, now);
}

/** The words of the bar over the grid: "2 Dogovora bez termina". */
export const looseBarLabel = (count: number): string => `${dogovora(count)} bez termina`;

/* ------------------------------------------------------------------------------------------------------------------ */
/* The dots of a day                                                                                                    */
/* ------------------------------------------------------------------------------------------------------------------ */

/**
 * Whose side a Dogovor is on, which is what a dot's colour says (the owner's sketch: green where I "Uskačeš", coral where it is "Tvoj
 * zadatak"). A Dogovor that does not say which side I am on has a quiet dot of its own, never a colour borrowed from one side.
 */
export type RoleKind = 'worker' | 'requester' | 'unknown';
export const roleKind = (entry: Pick<PlannerEntry, 'role'>): RoleKind =>
  entry.role === ROLE_WORKER ? 'worker' : entry.role === ROLE_REQUESTER ? 'requester' : 'unknown';
export type DayDots = Readonly<{ roles: readonly RoleKind[]; more: number }>;

/**
 * The dots of a day: one for the first Dogovor, and a second that says the other side when the day has both (so "uskačem" and "moj
 * zadatak" on one day never hide behind two dots of one colour); with more than two Dogovori the rest are a number, never more dots.
 */
export function dayDots(entries: readonly PlannerEntry[]): DayDots {
  if (!entries.length) return { roles: [], more: 0 };
  const kinds = entries.map(roleKind);
  const other = kinds.findIndex(kind => kind !== kinds[0]);
  const roles = kinds.length === 1 ? [kinds[0]] : [kinds[0], other > 0 ? kinds[other] : kinds[1]];
  return { roles, more: kinds.length - roles.length };
}

/**
 * A day as a screen reader hears it, which is also everything its dots say: "Subota, 10. okt, danas, 2 Dogovora, Uskačeš i Tvoj
 * zadatak, nešto čeka tebe". A dot is never the only way a day says it has something on it.
 */
export function daySpoken(day: string, entries: readonly PlannerEntry[], { today, now }: { today: string; now?: Date }): string {
  const parts = [dayHeading(day, now)];
  if (day === today) parts.push('danas');
  if (entries.length) {
    parts.push(dogovora(entries.length));
    const roles = [...new Set(entries.map(entry => entry.role).filter((role): role is string => !!role))];
    if (roles.length) parts.push(roles.join(' i '));
    if (entries.some(entry => entry.waits)) parts.push('nešto čeka Vas');
  }
  return parts.join(', ');
}
