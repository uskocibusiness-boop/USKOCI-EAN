import { Children, Fragment, type ReactNode } from 'react';
import { StyleSheet, View } from 'react-native';
import { Press } from '../Press';
import { T } from '../Text';
import { FactArt } from '../system/FactArt';
import { Glyph } from '../system/Glyph';
import { plural } from '../system/plural';
import { sys } from '../system/tokens';
import { publicRatingText } from '../../lib/publicRatingText';

/**
 * The three figures of a profile (owner's pick of 8 Oct 2026, "Lice i tri broja"): rating, finished and how reliably the person comes
 * as agreed, in ONE row under the face, with no line and no box (the only "table" a profile has). The public sheet uses only
 * the shared rating and the authorized aggregate of completed agreements; attendance reliability stays on the person's own profile.
 *
 * Every figure is the server's or it is not drawn: a figure the server did not return (a reliability the viewer may not read, a rating
 * that is not available) leaves its place to the other two, and a rating that does not exist YET says so in words ("Još nema ocena") instead of
 * a zero nobody counted. The person's own profile does not draw a reliability that does not exist yet either (owner's phone, 8 Oct 2026: what is
 * not there is not drawn); `reliabilityFigure(null)` represents too few Dogovori only for a view that actually includes reliability. Nothing here
 * computes a figure; it only writes down what came back.
 */
export type Figure = {
  /** The figure as the server gave it ("4,8", "9", "90 %"); null when there is none, and `word` says so. */
  value: string | null;
  /** The words that stand where a figure does not exist yet. */
  word?: string;
  /** What the figure is, under it, in the smallest type (12). */
  label: string;
  /** The rating carries the flat star beside its figure. */
  star?: boolean;
  /** How a screen reader says it, when "the figure and its label" is not enough ("Ocena 4,8, 12 ocena"). */
  spoken?: string;
  /** What a screen reader adds after it (where it goes, or what it is made of). */
  hint?: string;
};

/** A failed refresh keeps the last verified figure and offers its own read again. */
export type FigureRefresh = { refreshing: boolean; error: boolean; retryLabel: string; onRetry: () => void };

/** A rating the Serbian way: "4,8", "5,0", and two decimals only when the average really has two. */
export const ratingText = publicRatingText;
/** The words of the reliability figure everywhere it is said (the sentence under the figure). */
export const RELIABILITY_UNDER = 'dolazi kako je dogovoreno';

/** The rating of someone who has ratings: the star, the average and the count it stands on. */
export function ratingFigure(average: number, count: number | null): Figure {
  const label = count !== null && count > 0 ? plural(count, 'ocena', 'ocene', 'ocena') : 'ocena';
  return { value: ratingText(average), label, star: true, spoken: `Ocena ${ratingText(average)}, ${label}` };
}
/** A person without a rating yet: the words, never a star and never a zero average. */
export const NEW_RATING: Figure = { value: null, word: 'Još nema', label: 'ocena' };
/** How many Dogovori the person finished: "9 završenih", "1 završen". Zero is said as zero: the server counted it. */
export function finishedFigure(count: number): Figure {
  return { value: count.toLocaleString('sr-Latn-RS'), label: plural(count, 'završen', 'završena', 'završenih').replace(/^\S+\s/, '') };
}
/** How reliably the person comes as agreed: a percentage, or the words while there are too few Dogovori for one. */
export function reliabilityFigure(percent: number | null): Figure {
  return percent === null ? { value: null, word: 'Još nema procenta', label: RELIABILITY_UNDER } : { value: `${percent} %`, label: RELIABILITY_UNDER };
}

/** The row the three figures stand in; a cell that is not drawn leaves its share to the others. */
export function FigureRow({ children, testID }: { children: ReactNode; testID?: string }) {
  // V30: the figures stand flat on the page, a thin upright line between neighbours.
  const cells = Children.toArray(children);
  return <View testID={testID} style={s.row}>
    {cells.map((cell, i) => <Fragment key={i}>{i > 0 ? <View style={s.between} /> : null}{cell}</Fragment>)}
  </View>;
}

/**
 * One figure: the figure at 24/700 (or its words at 16/600), and what it is under it. With `onPress` it is a way in (the rating opens
 * "Ocene", the finished count opens the finished Dogovori) and says so with the quiet arrow every way onward ends in, and with its hint.
 */
export function FigureCell({ figure, onPress, testID, refresh }: {
  figure: Figure; onPress?: () => void; testID?: string; refresh?: FigureRefresh;
}) {
  const spoken = figure.spoken ?? `${figure.value ?? figure.word ?? ''} ${figure.label}`.trim();
  const body = <>
    {figure.value ? <View style={s.valueRow}>
      {figure.star ? <FactArt kind="star" size={16} /> : null}
      <T variant="priceLarge" style={s.ink}>{figure.value}</T>
    </View> : <T variant="bodyStrong" style={s.word}>{figure.word}</T>}
    <View style={s.labelRow}>
      <T variant="label" tone="muted" style={s.label}>{figure.label}</T>
      {onPress ? <Glyph name="caret-right" size={16} tone="muted" /> : null}
    </View>
  </>;
  if (refresh?.refreshing || refresh?.error) return <View testID={testID} style={s.cell}>
    {onPress ? <Press accessibilityRole="button" accessibilityLabel={spoken} accessibilityHint={figure.hint}
      scaleTo={sys.motion.scale.row} onPress={onPress} style={s.retainedFigure}>{body}</Press>
      : <View accessible accessibilityRole="text" accessibilityLabel={spoken} accessibilityHint={figure.hint} style={s.retainedFigure}>{body}</View>}
    {refresh.refreshing ? <T variant="note" tone="muted" accessibilityLiveRegion="polite" style={s.center}>Osvežavamo…</T>
      : <Press accessibilityRole="button" accessibilityLabel={refresh.retryLabel}
        accessibilityHint="Prikazan je poslednji učitani podatak. Ponovo proverava stanje." onPress={refresh.onRetry} style={s.refreshAction}>
        <T variant="note" tone="muted" style={s.center}>Nije osveženo</T>
        <T variant="note" style={s.action}>Osvežite</T>
      </Press>}
  </View>;
  if (!onPress) return <View testID={testID} accessible accessibilityRole="text" accessibilityLabel={spoken} accessibilityHint={figure.hint} style={s.cell}>{body}</View>;
  return <Press testID={testID} accessibilityRole="button" accessibilityLabel={spoken} accessibilityHint={figure.hint}
    scaleTo={sys.motion.scale.row} onPress={onPress} style={s.cell}>{body}</Press>;
}

/** An independently read figure says what is happening without drawing a false number. */
export function FigureCellPlaceholder({ label }: { label: string }) {
  return <View accessible accessibilityRole="text" accessibilityLabel={label} accessibilityState={{ busy: true }}
    accessibilityLiveRegion="polite" style={s.cell}>
    <T variant="note" tone="muted" style={s.center}>{label}</T>
  </View>;
}

/** A figure that could not be read: one short line and the one way to read it again, in the same place. */
export function FigureCellError({ message, retryLabel, onRetry }: { message: string; /** What a screen reader says for the retry ("Osvežite ocene"). */ retryLabel: string; onRetry: () => void }) {
  return <Press accessibilityRole="button" accessibilityLabel={retryLabel} accessibilityHint={message}
    scaleTo={sys.motion.scale.row} onPress={onRetry} style={s.cell}>
    <T variant="note" tone="muted" style={s.center}>{message}</T>
    <T variant="note" style={s.action}>Osvežite</T>
  </Press>;
}

const s = StyleSheet.create({
  // Two facts use the card's width instead of leaving a large empty centre; a third shares the same row.
  row: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: sys.space.sm },
  between: { width: StyleSheet.hairlineWidth, alignSelf: 'stretch', marginVertical: sys.space.sm, backgroundColor: sys.color.line },
  cell: { flexGrow: 1, flexShrink: 1, flexBasis: 0, minWidth: 0, minHeight: 64,
    alignItems: 'center', justifyContent: 'center', gap: 2, paddingVertical: sys.space.xs, paddingHorizontal: sys.space.xs },
  valueRow: { flexDirection: 'row', alignItems: 'center', gap: sys.space.xs },
  retainedFigure: { alignSelf: 'stretch', minHeight: 48, alignItems: 'center', justifyContent: 'center', gap: sys.space.xs },
  refreshAction: { alignSelf: 'stretch', minHeight: 48, alignItems: 'center', justifyContent: 'center' },
  labelRow: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: sys.space.xs, maxWidth: '100%' },
  ink: { color: sys.color.ink },
  word: { color: sys.color.ink, textAlign: 'center' },
  // `label` tracks wide for capitals; these are words, so the tracking is taken back.
  label: { letterSpacing: 0, textAlign: 'center', flexShrink: 1 },
  center: { textAlign: 'center' },
  action: { color: sys.color.green, fontWeight: '600' },
});
