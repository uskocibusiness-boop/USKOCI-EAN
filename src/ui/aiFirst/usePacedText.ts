import { useEffect, useRef, useState } from 'react';

/** Slowest pace (characters per second) and the longest a received backlog may take to appear. */
const MIN_CHARS_PER_SECOND = 70;
const CATCH_UP_SECONDS = 0.45;

/** Never end inside a surrogate pair. */
const safeEnd = (text: string, end: number) => {
  const code = text.charCodeAt(end - 1);
  return end < text.length && code >= 0xd800 && code <= 0xdbff ? end + 1 : end;
};

/**
 * The model often delivers a reply in one or two large pieces. Showing each piece at once makes the text jump; this reveals
 * the received text at an even pace that speeds up with the backlog, so it always catches up within about half a second.
 * Presentation only: `text` stays the authority, and reduced motion shows it whole.
 */
export function usePacedText(text: string, reduced: boolean): string {
  const [shown, setShown] = useState(() => reduced ? text.length : 0);
  const position = useRef(reduced ? text.length : 0);
  useEffect(() => {
    const length = text.length;
    let frame = 0, last = 0, carry = 0;
    const step = (now: number) => {
      const elapsed = last && now > last ? Math.min(0.1, (now - last) / 1000) : 1 / 60;
      last = now;
      const from = Math.min(position.current, length);
      if (reduced || from >= length) { position.current = length; setShown(length); return; }
      carry += Math.max(MIN_CHARS_PER_SECOND, (length - from) / CATCH_UP_SECONDS) * elapsed;
      const advance = Math.floor(carry);
      if (advance >= 1) {
        carry -= advance;
        position.current = safeEnd(text, Math.min(length, from + advance));
        setShown(position.current);
      }
      if (position.current < length) frame = requestAnimationFrame(step);
    };
    frame = requestAnimationFrame(step);
    return () => cancelAnimationFrame(frame);
  }, [text, reduced]);
  return text.slice(0, Math.min(shown, text.length));
}
