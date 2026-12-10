import { useEffect, useState } from 'react';

/**
 * How long a screen that fills from several independent reads may keep its skeleton while the slower reads are still on their way.
 * Past it, what has arrived is shown and the rest joins later, so one slow read never holds the whole screen (the reason the reads
 * were split in the first place).
 */
export const FIRST_PAINT_WAIT_MS = 1200;

/**
 * Whether a screen built from several independent reads may draw its content for the first time (owner, 05.12.2026: "kartice skaču").
 *
 * Each section of Početna is its own read. Drawn the moment any one of them answered, the sections then landed one by one, each
 * above or between the ones already there, and every card on the screen moved down with each arrival. So the first paint waits
 * until every read has answered (`settled`: data or a failure) or until `waitMs` has passed since the screen began waiting,
 * whichever is first. Once drawn it stays drawn: a refresh keeps its rows and moves nothing. When the screen has nothing at all
 * again (`empty`: an account change, or the app forgot what it showed), the wait starts over.
 */
export function useSettledReveal(settled: boolean, empty: boolean, waitMs: number = FIRST_PAINT_WAIT_MS): boolean {
  const [shown, setShown] = useState(false);
  const [timedOut, setTimedOut] = useState(false);
  // Derived during render (no effect, no frame with the wrong answer): back to waiting when nothing is left, shown once ready.
  if (empty && (shown || timedOut)) { setShown(false); setTimedOut(false); }
  else if (!empty && !shown && (settled || timedOut)) setShown(true);
  useEffect(() => {
    if (shown || timedOut) return;
    const timer = setTimeout(() => setTimedOut(true), waitMs);
    return () => clearTimeout(timer);
  }, [shown, timedOut, waitMs]);
  return shown && !empty;
}
