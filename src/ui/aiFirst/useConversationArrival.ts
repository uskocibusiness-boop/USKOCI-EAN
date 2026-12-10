import { useEffect, useRef, useState } from 'react';
import { AccessibilityInfo } from 'react-native';

type Message = { id: string; fromAi: boolean; body: string };
export type ConversationArrivalInput = {
  messages: readonly Message[];
  streamingText?: string;
  sentMessage?: string | null;
  busy?: boolean;
  /** Account/conversation incarnation. A replacement is history, even if its message IDs happen to match. */
  conversationKey?: string;
};
type Memory = {
  key: string | undefined; committed: boolean; baselined: boolean;
  seen: Set<string>;
  lastSent: string | null; preview: string | null;
  streamPending: boolean; streamConsumed: boolean; streamVisible: boolean;
  /** What the last real change brought: rows that enter, and committed assistant rows to announce. */
  entering: ReadonlySet<string>; announcements: readonly Message[];
};
const NONE: ReadonlySet<string> = new Set();
const empty = (key: string | undefined): Memory => ({ key, committed: false, baselined: false,
  seen: new Set(), lastSent: null, preview: null,
  streamPending: false, streamConsumed: false, streamVisible: false, entering: NONE, announcements: [] });
const sameState = (a: Memory, b: Memory) => a.key === b.key && a.committed === b.committed && a.baselined === b.baselined
  && a.seen === b.seen && a.lastSent === b.lastSent && a.preview === b.preview && a.streamPending === b.streamPending
  && a.streamConsumed === b.streamConsumed && a.streamVisible === b.streamVisible;

/**
 * Presentation bookkeeping for ONE owned conversation. `messages` are canonical completed rows; fragments belong
 * only in `streamingText`. Busy/retry state is not evidence that a history row is new, or that a fragment is complete.
 * Call shouldEnter for each rendered message and combine with the shell's existing reduced-motion preference.
 * Only committed new assistant rows are announced, once by ID. Stream fragments never trigger speech.
 */
export function useConversationArrival(input: ConversationArrivalInput) {
  // WI-40: the ledger is React state, advanced during render only when it really changes. An abandoned or StrictMode
  // render discards its own update, so repeated reads cannot consume an entrance; no ref is read during render.
  const [stored, setStored] = useState<Memory>(() => empty(input.conversationKey));
  const prior = stored.key === input.conversationKey ? stored : empty(input.conversationKey);
  // Stream fragments and composer keystrokes do not add canonical IDs. Share the committed ledger until a real
  // arrival requires a copy; never mutate a prior render's ledger while computing the next one.
  const next: Memory = { ...prior };
  const sent = input.sentMessage?.trim() || null, stream = !!input.streamingText?.trim();
  if (sent && sent !== prior.lastSent) {
    next.preview = sent;
    next.streamPending = false; next.streamConsumed = false;
  }
  next.lastSent = sent;
  if (!stream && prior.streamVisible) next.streamConsumed = false;
  if (stream && !next.streamConsumed) next.streamPending = true;
  next.streamVisible = stream;

  // Initial history can arrive asynchronously after an empty render. Only an actually visible local preview/stream
  // establishes a live first turn; an initially busy restored intent with no text must remain a silent history read.
  let firstArrival = input.messages.length;
  if (prior.committed && input.messages.length) {
    if (!prior.baselined) {
      if (next.preview) {
        const index = input.messages.findLastIndex(message => !message.fromAi && message.body.trim() === next.preview);
        if (index >= 0) firstArrival = index;
      }
      if (firstArrival === input.messages.length && next.streamPending) {
        const index = input.messages.findLastIndex(message => message.fromAi);
        if (index >= 0) firstArrival = index;
      }
    } else {
      const lastKnown = input.messages.findLastIndex(message => prior.seen.has(message.id));
      // Prepended history is not an arrival. An unanchored wholesale replacement is history unless a live turn was seen.
      if (lastKnown >= 0) firstArrival = lastKnown + 1;
      else if (next.preview || next.streamPending) firstArrival = 0;
    }
  }
  const entering = new Set<string>(), announcements: Message[] = [];
  input.messages.forEach((message, index) => {
    if (next.seen.has(message.id)) return;
    if (next.seen === prior.seen) next.seen = new Set(prior.seen);
    next.seen.add(message.id);
    if (index < firstArrival) return;
    if (message.fromAi) {
      if (!next.streamPending && message.body.trim()) entering.add(message.id);
      if (next.streamPending) { next.streamPending = false; next.streamConsumed = stream; }
      if (message.body.trim()) announcements.push(message);
    } else if (next.preview && message.body.trim() === next.preview) {
      next.preview = null; // This user row already appeared as sentMessage; the replacement stays still.
    } else entering.add(message.id);
  });
  next.committed = true;
  next.baselined = prior.baselined || input.messages.length > 0;
  // Unchanged ledger (the confirming pass, a keystroke, a re-render): what the last change brought stays as it was.
  // Any real change replaces it, so a row remounted later (a live reply handing its row back) never enters again.
  const current = sameState(prior, next) && prior === stored ? stored
    : { ...next, entering: entering.size ? entering : NONE, announcements };
  if (current !== stored) setStored(current);

  const announced = useRef<{ key: string | undefined; ids: Set<string> }>({ key: undefined, ids: new Set() });
  const toAnnounce = current.announcements, key = current.key;
  useEffect(() => {
    // StrictMode replays effects; marking before speaking makes that replay silent. A new conversation starts its own ledger.
    if (announced.current.key !== key) announced.current = { key, ids: new Set() };
    for (const message of toAnnounce) {
      if (announced.current.ids.has(message.id)) continue;
      announced.current.ids.add(message.id);
      AccessibilityInfo?.announceForAccessibility?.(`USKOČI: ${message.body}`);
    }
  }, [toAnnounce, key]);
  const enter = current.entering;
  return { shouldEnter: (id: string) => enter.has(id) };
}
