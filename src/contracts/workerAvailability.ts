/** Legacy V1 signed Worker snapshot shape only; not an active editor or agreement schedule. */
export type AvailabilityRule = Readonly<{
  id: string; weekdays: readonly number[]; startTime: string; endTime: string;
  startsOn: string; endsOn: string | null; label: string; active: boolean;
}>;
export type AvailabilityWindow = Readonly<{
  id: string; startsAt: string; endsAt: string; state: 'AVAILABLE' | 'UNAVAILABLE'; label: string;
}>;
export type WorkerAvailabilityInput = Readonly<{
  timezone: string;
  /** Legacy persisted value only; never editable, displayed, matched or used to rank dispatch. */
  availableNow: boolean;
  rules: readonly AvailabilityRule[]; windows: readonly AvailabilityWindow[];
}>;
