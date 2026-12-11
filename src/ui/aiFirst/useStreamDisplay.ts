import { useEffect, useLayoutEffect, useRef, useState } from 'react';

type Input = {
  conversationKey?: string;
  streamingText?: string;
  sentMessage?: string | null;
  pending: boolean;
  /** Only the authoritative, completed conversation rows belong here. */
  messages: readonly { id: string; fromAi: boolean; body?: string }[];
  /** The live row is on screen as "USKOČI piše…" (dots) for this turn. */
  typing?: boolean;
};
type Memory = {
  /** Reveal identity: a new object means the paced text starts again from nothing. */
  owner: object;
  key: string | undefined; sent: string | null; pending: boolean;
  /** Last assistant row when this turn began; a different one is this turn's completed reply. */
  baseline: string | undefined;
  received: string; target: string;
  /** The live row (dots or text) was drawn for this turn, so its completed reply continues in that row. */
  live: boolean;
  committedId: string | null;
  /** A completed reply arrived without a live row (history): no stream belongs to this turn any more. */
  ended: boolean;
};
export type StreamDisplay = {
  /** Identity of this turn's reveal; a new object starts the paced text from nothing. */
  owner: object;
  /** Received, Unicode-safe text of this turn (stream prefix, or the completed reply that took the row over). */
  text: string;
  /** The completed assistant row that now owns the live row, drawn in the same place without remounting. */
  committedId: string | null;
};
type GraphemeSegmenter = { segment(text: string): Iterable<{ index: number }> };

// Hermes versions without Segmenter use the conservative word boundary below.
// No polyfill or provider call is needed for a preview.
let segmenter: GraphemeSegmenter | null = null;
try {
  const Constructor = (Intl as unknown as { Segmenter?: new (locale: string, options: { granularity: 'grapheme' }) => GraphemeSegmenter }).Segmenter;
  if (Constructor) segmenter = new Constructor('sr', { granularity: 'grapheme' });
} catch { /* Word boundaries remain available when Intl/Segmenter is absent. */ }

/**
 * The final grapheme may still receive a combining mark, skin tone or ZWJ
 * continuation in the next delta. Keep it pending until another grapheme
 * arrives. The canonical message, never a timer, exposes the final tail.
 */
function validUtf16End(raw: string): number {
  // Transport chunks may end between UTF-16 surrogates. Do not expose a lone
  // surrogate, even when a platform segmenter would accept it as a character.
  let validEnd = 0;
  while (validEnd < raw.length) {
    const unit = raw.charCodeAt(validEnd);
    if (unit >= 0xd800 && unit <= 0xdbff) {
      const low = raw.charCodeAt(validEnd + 1);
      if (!(low >= 0xdc00 && low <= 0xdfff)) break;
      validEnd += 2;
    } else {
      if (unit >= 0xdc00 && unit <= 0xdfff) break;
      validEnd++;
    }
  }
  return validEnd;
}

export function stableStreamPrefix(raw: string): string {
  const valid = raw.slice(0, validUtf16End(raw));
  if (segmenter) {
    try {
      let end = 0;
      for (const part of segmenter.segment(valid)) end = part.index;
      return valid.slice(0, end);
    } catch { /* Keep the same safe fallback if this runtime cannot segment. */ }
  }
  // Hold the unfinished word rather than approximate the Unicode algorithm.
  // Emoji-only/other-script tails wait for a safe next word or the complete
  // canonical message; CRLF stays intact.
  const boundaries = /[ \t\r\n]+(?=[!-~ČĆŠĐŽčćšđžА-Яа-яЂЈЉЊЋЏђјљњћџ])/g;
  let end = 0, match: RegExpExecArray | null;
  while ((match = boundaries.exec(valid))) end = match.index + match[0].length;
  // A space terminates the preceding ordinary word even before the next
  // grapheme arrives. Keep the space itself pending unless its right boundary
  // is known; a combining mark may attach to it. Scan all such breaks so a
  // subsequent emoji or combining mark cannot retract an already shown word.
  const wordEnds = /[!-~ČĆŠĐŽčćšđžА-Яа-яЂЈЉЊЋЏђјљњћџ](?=[ \t\r\n])/g;
  while ((match = wordEnds.exec(valid))) end = Math.max(end, match.index + 1);
  return valid.slice(0, end);
}

/**
 * Owner, 23.11.2026: the sentence used to stop before its last word until the server had saved the whole turn (a second
 * or two), because the last word waits for a following character. When the stream has been quiet for a moment and
 * the last character is an ordinary letter, digit or punctuation mark (never an emoji, joiner or combining mark that
 * could still grow), the whole received text is safe to show.
 */
export const STREAM_QUIET_MS = 300;
const PLAIN_LAST = /[\p{Script=Latin}\p{Script=Cyrillic}\p{Nd}\p{P}\p{Zs}]$/u;
export function quietStreamText(raw: string): string {
  const stable = stableStreamPrefix(raw);
  if (!PLAIN_LAST.test(raw) || validUtf16End(raw) !== raw.length) return stable;
  return raw;
}

function sameMemory(a: Memory | null, b: Memory): boolean {
  return !!a && a.owner === b.owner && a.key === b.key && a.sent === b.sent && a.pending === b.pending && a.baseline === b.baseline
    && a.received === b.received && a.target === b.target && a.live === b.live && a.committedId === b.committedId && a.ended === b.ended;
}

/**
 * Presentation only: which received text belongs to the live assistant row and
 * which completed row has taken that row over. Real deltas only; a readback row
 * always wins. Received text is drawn immediately, without a second client-side reveal clock.
 */
export function useStreamDisplay(input: Input): StreamDisplay {
  // WI-40: the previous turn is React state, updated during render when it changes ("storing information from
  // previous renders"). An abandoned or StrictMode render discards its own update, exactly like the former
  // commit-time ref, but nothing reads a ref during render, so the compiler can memoize this hook.
  const [previous, setMemory] = useState<Memory | null>(null);
  const committed = useRef<Memory | null>(null);
  const raw = input.streamingText ?? '';
  // Scope a quiet-tail timer to the actual reveal owner, not only its text.
  // Identical text in a retry or different conversation is not the same turn.
  const [quiet, setQuiet] = useState<{ owner: object; raw: string } | null>(null);
  const sent = input.sentMessage?.trim() || null;
  const lastAi = input.messages.findLast(message => message.fromAi);
  // Callers already clear their stream on abort, retry and account teardown.
  // A new sent draft or a fresh pending turn also separates back-to-back turns.
  const replace = !previous || previous.key !== input.conversationKey
    || (sent !== null && sent !== previous.sent) || (input.pending && !previous.pending);
  let next: Memory = replace
    ? { owner: {}, key: input.conversationKey, sent, pending: input.pending, baseline: lastAi?.id, received: '', target: '',
        live: false, committedId: null, ended: false }
    : { ...previous, pending: input.pending };
  // Nothing of this turn is on screen yet: loaded or refreshed history only moves the baseline.
  if (!next.live && !next.received && !next.committedId && !next.ended) next.baseline = lastAi?.id;
  if (!next.committedId && !next.ended && lastAi && lastAi.id !== next.baseline) {
    // The reply of a turn whose row is on screen continues in that row; anything else is ordinary history.
    const takesOver = next.live && input.messages.at(-1)?.id === lastAi.id && !!lastAi.body?.trim();
    next = takesOver ? { ...next, committedId: lastAi.id, received: '', target: '' }
      : { ...next, ended: true, received: '', target: '', owner: {} };
  } else if (!next.committedId && !next.ended) {
    if (!raw) {
      // An explicit clear (abort, refusal, retry) drops the preview; new text starts a fresh reveal.
      if (next.received) next = { ...next, received: '', target: '', owner: {} };
    } else if (raw !== next.received && raw.startsWith(next.received)) {
      const target = stableStreamPrefix(raw);
      // A truncated/replaced provider snapshot cannot erase already visible
      // words. It stays a preview until its canonical readback or explicit clear.
      if (target.startsWith(next.target)) next = { ...next, received: raw, target };
    } else if (quiet?.owner === next.owner && quiet.raw === raw && raw === next.received) {
      const whole = quietStreamText(raw);
      if (whole !== next.target && whole.startsWith(next.target)) next = { ...next, target: whole };
    }
  }
  const text = next.committedId ? input.messages.find(message => message.id === next.committedId)?.body ?? '' : next.target;
  if (!next.live && (text || input.typing)) next = { ...next, live: true };
  // Converges in one extra pass: recomputing from `next` yields an equal memory.
  if (!sameMemory(previous, next)) setMemory(next);
  const settled = next;
  useLayoutEffect(() => { committed.current = settled; });
  const quietOwner = next.owner;
  const waitForTail = !next.committedId && !next.ended && !!raw
    && raw === next.received && raw !== next.target && PLAIN_LAST.test(raw);
  useEffect(() => {
    if (!waitForTail) return;
    const timer = setTimeout(() => {
      if (committed.current?.owner === quietOwner && committed.current.received === raw) {
        setQuiet({ owner: quietOwner, raw });
      }
    }, STREAM_QUIET_MS);
    return () => clearTimeout(timer);
  }, [raw, quietOwner, waitForTail]);
  return { owner: next.owner, text, committedId: next.committedId };
}
