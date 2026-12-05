import type { NotificationSettings } from '../../contracts/notificationPreferences';

const TIME = /^(?:[01]\d|2[0-3]):[0-5]\d(?::[0-5]\d(?:\.\d{1,6})?)?$/;

/** The one problem a quiet-hours draft has before it is saved, or null. Equal start and end are refused here because the
 * server treats them as no window at all (WI-34); a person who picks them never meant "no quiet hours". */
export function quietHoursDraftProblem(value: Pick<NotificationSettings, 'quiet_timezone' | 'quiet_hours_enabled' | 'quiet_start' | 'quiet_end'>): string | null {
 if (!value.quiet_timezone.trim()) return 'Izaberite vremensku zonu za tihe sate.';
 if (!value.quiet_hours_enabled) return null;
 if (!value.quiet_start || !value.quiet_end) return 'Za tihe sate izaberite početak i kraj.';
 if (!TIME.test(value.quiet_start) || !TIME.test(value.quiet_end)) return 'Vreme tihih sati nije ispravno. Izaberite ga ponovo.';
 if (value.quiet_start.slice(0, 5) === value.quiet_end.slice(0, 5)) return 'Početak i kraj tihih sati moraju biti različiti.';
 return null;
}
