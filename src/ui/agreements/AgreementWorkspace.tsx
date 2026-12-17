import { useEffect, useRef, useState } from 'react';
import { AccessibilityInfo, ScrollView, StyleSheet, useWindowDimensions, View, type LayoutChangeEvent } from 'react-native';
import type { DogovorProjekcija } from '../../contracts/projections';
import { FlowFooter } from '../system/FlowFooter';
import { Surface } from '../system/Surface';
import { brandAction, sys } from '../system/tokens';
import { useTextScale } from '../system/textScale';
import { T } from '../Text';
import { V2Action } from '../v2/V2Action';

/**
 * Presentation pieces of the Agreement workspace, recomposed from zero (owner, 2026-09-23: the HTML prototypes document function, not
 * layout; composition spec 2026-10-07, 4.9). A Dogovor is read in one pass: where it stands and what comes next, the terms, the contact
 * and the place, then the few things that can be opened. Sections are parted by space and rows by their own inset lines; a tint is spent
 * only where something waits for a person (a proposal, a confirmation, a problem); nothing else is a box. No state lives here; the route
 * owns reads, writes, journals and guards.
 * This module must stay free of reanimated hooks and inbox reads (route tests isolate those), so it uses only Press/T/icons/V2Action.
 */

export type WorkspaceTone = 'green' | 'warn' | 'muted' | 'danger';

export const stateTone = (state: DogovorProjekcija['stanje']): WorkspaceTone =>
  state === 'CANCELLED' || state === 'COMPLETED' ? 'muted' : state === 'AWAITING_REQUESTER' ? 'warn' : 'green';


/** The step's own words where the step is mine, shared by the step card and the head of Poruke. */
const CONFIRM_WAITS_FOR_ME = 'Završetak je označen i čeka Vašu potvrdu';
/** A finished Dogovor while my rating is due, in the Dogovori list's words for it (owner, 2026-09-23). */
export const RATING_WAITS_FOR_ME = 'Čeka Vašu ocenu';

/**
 * What this Dogovor waits for from ME, if anything, in the step's order and words: a completion the other side marked, which I as the requester
 * confirm, then my rating once the review read says it is due. A completion the other side has to
 * confirm, or a rating the read could not answer for ("UNKNOWN" is no claim that it waits) gives null. The head of Poruke
 * says it (review r4 rd: the bar used to show the state there, and Poruke no longer said that the Dogovor waits for me).
 */
export function agreementWaitsForMe({ state, requester, ownRating }: {
  state: DogovorProjekcija['stanje']; requester: boolean;
  ownRating: 'DUE' | 'GIVEN' | 'CLOSED' | 'UNKNOWN' | 'NOT_APPLICABLE';
}): string | null {
  if (state === 'AWAITING_REQUESTER') return requester ? CONFIRM_WAITS_FOR_ME : null;
  return state === 'COMPLETED' && ownRating === 'DUE' ? RATING_WAITS_FOR_ME : null;
}

/** An explanation that stands behind an "ⓘ" (`system/InfoButton`) instead of on the screen: the question it answers, and a few short lines. */
export type AgreementInfo = { title: string; lines: readonly string[] };

/**
 * How a Dogovor goes, for the "ⓘ" at its head (owner, 8 Oct 2026: too much text; the coordinator: "na ekranu jedna rečenica ili ništa, ostalo iza ⓘ").
 * The screen keeps one sentence about the next step; what follows it - the other side's answer, the term in which it is given, the rating - is
 * here, in the order it happens and in the words of the buttons. Said to each side from its own place: the one who does the work marks it done,
 * the one who asked for it confirms. No hours are named: the server's own deadline is on the screen while the confirmation is awaited.
 */
export function agreementStepsInfo({ worker }: { worker: boolean }): AgreementInfo {
  return { title: 'Kako ide Dogovor', lines: [
    worker ? 'Kad završite zadatak, dodirnite „Zadatak je gotov“.' : 'Osoba koja uskače javlja da je zadatak gotov.',
    worker ? 'Druga strana potvrđuje završetak ili prijavljuje problem.' : 'Vi potvrđujete završetak ili prijavljujete problem.',
    worker ? 'Ako nema odgovora u roku, Dogovor se zatvara sam.' : 'Ako ne odgovorite u roku, Dogovor se zatvara sam.',
    'Kad je završetak potvrđen, možete da ocenite saradnju.',
  ] };
}

/** Native ScrollView has no useful intrinsic height here. Measure only the message; both commands stay outside it. */
function RecoveryMessage({ message, limit }: { message: string; limit: number }) {
  const [contentHeight, setContentHeight] = useState<number | null>(null);
  return <ScrollView testID="agreement-action-recovery" style={[s.feedbackScroll, { height: Math.min(contentHeight ?? limit, limit) }]}
    keyboardShouldPersistTaps="handled" nestedScrollEnabled scrollEnabled={contentHeight === null || contentHeight > limit}
    onContentSizeChange={(_width, height) => {
      if (!Number.isFinite(height) || height <= 0) return;
      const measured = Math.ceil(height);
      setContentHeight(current => current === measured ? current : measured);
    }}>
    <T accessibilityRole="alert" variant="note" style={s.feedbackText}>{message}</T>
  </ScrollView>;
}

/**
 * The foot of the Dogovor: at most one brand action per state, and none when nothing waits for the person - then it is one grey sentence
 * of the state (`quiet`). It is the system's `FlowFooter` (the one foot of every screen: the gutter across, 12 over and under, a line
 * above), and the one green thing on the screen. The second button, "Otvorite poruke", is gone: the Poruke tab stands at the top of the same
 * screen, so the foot said it twice and took a quarter of it. `statusText` is the quiet line above ("Osvežavamo…", "Čuvamo promenu…").
 */
export function WorkspaceFooter({ brand, quiet, loading = false, statusText, notice, onLayout }: {
  brand: { label: string; onPress: () => void; disabled?: boolean } | null;
  /** Said in place of the action when there is none. */
  quiet?: string | null;
  loading?: boolean;
  statusText?: string | null;
  notice?: { message: string; refresh: () => void; refreshing: boolean } | null;
  /** The screen reads the footer's height to keep the outcome bar above it. */
  onLayout?: (event: LayoutChangeEvent) => void;
}) {
  const { width, height } = useWindowDimensions(), textScale = useTextScale();
  // Bound the reading area, never the footer: enlarged command labels keep their full natural touch height.
  const messageLimit = Math.max(48, Math.min(180, Math.floor(height / 4)));
  const recoveryMessage = notice?.message || null;
  const announcedRecovery = useRef<string | null>(null);
  useEffect(() => {
    if (recoveryMessage === announcedRecovery.current) return;
    announcedRecovery.current = recoveryMessage;
    // The recovery mounts with its text, so announce it directly on both platforms instead of also using a live region.
    // Clearing the message resets the episode: the same failure after a later attempt must be heard again.
    if (recoveryMessage) AccessibilityInfo.announceForAccessibility(recoveryMessage);
  }, [recoveryMessage]);
  // A footer with nothing to say draws nothing, so a finished Dogovor does not carry an empty padded bar.
  if (!brand && !quiet && !notice && !statusText) return null;
  return <View testID="agreement-action-footer" onLayout={onLayout} style={s.foot}>
    <FlowFooter>
      {notice ? <Surface kind="note" tone="warn">
        <RecoveryMessage key={JSON.stringify([notice.message, width, textScale])} message={notice.message} limit={messageLimit} />
        <V2Action label="Osvežite status Dogovora" kind="quiet" loading={notice.refreshing}
          disabled={notice.refreshing} onPress={notice.refresh} />
      </Surface> : statusText ? <T variant="note" tone="muted" style={s.statusLine}>{statusText}</T> : null}
      {brand ? <V2Action label={brand.label} disabled={brand.disabled} loading={loading && !!brand.disabled}
        onPress={brand.onPress} style={brandAction} />
        : quiet ? <T testID="agreement-quiet-line" variant="note" tone="muted" style={s.quietLine}>{quiet}</T> : null}
    </FlowFooter>
  </View>;
}

const s = StyleSheet.create({
  // The foot is never squeezed by what stands above it: its message is bounded on its own, and the actions keep their full height.
  foot: { flexShrink: 0 },
  next: { gap: sys.space.sm },
  nextWaiting: { gap: sys.space.sm },
  nextHead: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm },
  dot: { width: 8, height: 8, borderRadius: sys.radius.pill },
  // The title takes the line, so what stands at its end (the "ⓘ") is at the end of the line and not after the last word.
  nextTitle: { color: sys.color.ink, flexGrow: 1, flexShrink: 1 },
  // The words start where the title's start (the dot and its gap are 16).
  nextBody: { paddingLeft: sys.space.base },
  feedbackScroll: { flexGrow: 0, flexShrink: 0 },
  feedbackText: { color: sys.color.ink },
  // The state in words where no action stands: grey, centred, as tall as the sentence needs - never a faded ghost of a button.
  quietLine: { textAlign: 'center', paddingVertical: sys.space.xs },
  statusLine: { textAlign: 'center' },
});
