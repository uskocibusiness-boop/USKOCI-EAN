import { memo } from 'react';
import { StyleSheet, View } from 'react-native';
import Animated from 'react-native-reanimated';
import type { PotrebaProjekcija } from '../../contracts/projections';
import { needScheduleText, readableTitle } from '../../data/needDetailPresentation';
import { ownTaskStanding } from '../../data/ownTaskStanding';
import { FactRow } from '../system/FactRow';
import { FactArt } from '../system/FactArt';
import { osoba } from '../system/plural';
import { STATUS_CHIPS, StatusChip } from '../system/StatusChip';
import { Surface } from '../system/Surface';
import { sys } from '../system/tokens';
import { usePressLift } from '../system/usePressLift';
import { useLayoutClass } from '../system/textScale';
import { Press } from '../Press';
import { T } from '../Text';
import { TaskDecisionValue } from './detail/TaskDecision';
import { recordBody, recordFlush, recordTitle } from './offer/RecordParts';
import { Glyph } from '../system/Glyph';
import { layout } from '../system/layout';
import { taskPlace, taskSpoken, taskValue } from './TaskFace';

/**
 * One of MY tasks in the "Moji zadaci" list (plan 2.2 and 3.5, owner 2026-10-07; composition spec 4.5, 2026-10-08). It is a
 * `Surface record` of about 200 dp where it used to be 304, because it says the same things in one rhythm (16 inside, 12 between
 * the parts), and since the owner's phone of 8 Oct 2026 in the SAME words as the card of the Zadaci family (one card look):
 *
 *   1. the state, as the app's one `StatusChip` in the owner's eight words (Nacrt, Objavljen, Bira se · N, Dogovoren, U toku, Završen,
 *      Otkazan, Istekao); every row that has an honest word wears one (`ownTaskStanding` says which, and says nothing it cannot
 *      support);
 *   2. the title (18/24, two lines at most; the whole of it is what a screen reader hears);
 *   3. the facts as rows of one kind, each with its picture: what it pays (the sum with what it buys, or the price tag and "Tražim ponude"; a
 *      word is never drawn as an amount), where, when and chosen/required people. Drafts show the requirement when more than one person is needed;
 *   4. the ONE line of data ("Još nema prijava", "3 prijave"). When it is the way to the applications waiting for my choice it is the card's
 *      foot ("noga"), its own target under a line and never inside the body: one touch to the applications instead of two. Only a task that
 *      waits for my decision has a foot; any other line is a quiet line of the body, and a draft has none.
 *
 * "Čeka prijave" is not a word of this row: it said "has applications" and read as "has none". The body opens the task, as it always
 * did. The frame gives under the finger as ONE object (`usePressLift`, the row rung, 0.985), and nothing moves under reduced motion.
 * The requirement of the task (a vehicle, a tool) is not drawn here: I wrote it, and the task shows it.
 */
function OwnTaskCardBase({ item, onOpen, onApplications, disabled = false, sectionSays = false }: {
  item: PotrebaProjekcija; onOpen: () => void;
  /** Opens the applications that wait for my choice. Without it the next step is still said, as a plain sentence. */
  onApplications?: () => void;
  disabled?: boolean;
  /**
   * The list's own group already says what state the task is in ("Čeka tvoj izbor", "Objavljeno", "Dogovoreno", or the list of drafts), so
   * the card does not wear the state chip a second time (a division said twice, "Papir na stolu", the owner's pick of 2026-10-08), and
   * the card is still heard with its state, so it stands alone for a screen reader that lands on it.
   */
  sectionSays?: boolean;
}) {
  const title = readableTitle(item.naslov);
  const { stacked } = useLayoutClass();
  const standing = ownTaskStanding(item);
  const chip = standing.chip;
  // The agreed group does not say that a fixed work window is already in progress.
  const drawnChip = sectionSays && chip?.status !== 'task.now' ? null : chip;
  const value = taskValue(item);
  const place = taskPlace(item);
  const schedule = item.schedule ? needScheduleText(place.remote && item.schedule.kind === 'REMOTE_ANYTIME'
    ? { ...item.schedule, kind: 'FLEXIBLE' } : item.schedule, item.taskTimezone) : item.vremeTekst;
  const foot = standing.toApplications && onApplications ? standing.next : null;
  const sentence = foot ? null : standing.next;
  const chipWords = chip ? `${STATUS_CHIPS[chip.status].word}${chip.detail ? `, ${chip.detail}` : ''}` : null;
  // Capacity is independent from applications: eight applications can still mean 0/2 chosen.
  // Drafts show only their requirement. Unknown capacity must not become a made-up zero.
  const { ukupno, popunjeno } = item.pokrivenost;
  const knownCapacity = Number.isSafeInteger(ukupno) && ukupno > 0 && Number.isSafeInteger(popunjeno) && popunjeno >= 0 && popunjeno <= ukupno;
  const people = item.stanje === 'NACRT'
    ? ukupno > 1 ? `Treba ${osoba(ukupno)}` : null
    : knownCapacity ? `${popunjeno}/${ukupno}` : 'Popunjenost nije dostupna';
  // V17's occupancy mark is separate from the number of applications and always uses actual filled/required places.
  const shownPeople = people;
  const spokenPeople = item.stanje === 'NACRT' ? people
    : knownCapacity ? `Popunjeno ${popunjeno} od ${ukupno} mesta` : people;
  const spoken = taskSpoken({ status: chipWords, value, budget: true, place: place.text, schedule, requirement: null,
    places: spokenPeople, next: sentence });
  const lift = usePressLift();

  return <Animated.View style={lift.style}>
    <Surface kind="record" style={recordFlush}>
      <Press accessibilityRole="button" accessibilityLabel={`Otvorite zadatak ${title}`} accessibilityValue={{ text: spoken }}
        accessibilityState={{ disabled }} disabled={disabled} onPress={onOpen} onPressIn={lift.give} onPressOut={lift.settle} scaleTo={1}
        style={recordBody}>
        <View pointerEvents="none" style={s.body}>
          {drawnChip ? <View style={s.top}>
            {/* The card is heard once, as one sentence (`taskSpoken`); its chip is not a stop of its own. */}
            <View importantForAccessibility="no-hide-descendants" accessibilityElementsHidden>
              <StatusChip status={drawnChip.status} detail={drawnChip.detail} /></View>
          </View> : null}
          <T variant="cardTitle" style={recordTitle}>{title}</T>
          <View style={s.facts}>
            <TaskDecisionValue need={item} size="card" />
            <FactRow art={place.remote ? 'remote' : 'pin'} value={place.text} />
            <FactRow art="calendar" value={schedule} />
          </View>
          {/* One line under the facts: what is next on the left, who is chosen on the right, never drawn over each other. */}
          {!foot && (sentence || shownPeople) ? <View style={[s.bottomRow, stacked && s.bottomStacked]}>
            {sentence ? <T variant="note" tone="muted" style={!stacked && s.grow}>{sentence}</T> : !stacked ? <View style={s.grow} /> : null}
            {shownPeople ? <View style={s.capacity}>
              <FactArt kind="users" size={24} cut="art" />
              <T variant="note" style={s.capacityFraction}>{shownPeople}</T>
            </View> : null}
          </View> : null}
        </View>
      </Press>
      {/* V30: the way to the applications and the filled places share one line under a single rule. */}
      {foot ? <View style={s.footRow}>
        <Press accessibilityRole="button" accessibilityLabel={`Pogledajte prijave, ${foot}. Zadatak: ${title}`} accessibilityHint="Otvara prijave za izbor."
          accessibilityState={{ disabled }} disabled={disabled} onPress={onApplications!} onPressIn={lift.give} onPressOut={lift.settle}
          scaleTo={1} hitSlop={0} style={s.footPress}>
          <T variant="bodyStrong" style={disabled ? s.footOff : s.footOn}>{foot}</T>
          <Glyph name="caret-right" size={20} tone={disabled ? 'muted' : 'green'} />
        </Press>
        {shownPeople ? <View style={s.capacity} importantForAccessibility="no-hide-descendants" accessibilityElementsHidden>
          <FactArt kind="users" size={24} cut="art" />
          <T variant="note" style={s.capacityFraction}>{shownPeople}</T>
        </View> : null}
      </View> : null}
    </Surface>
  </Animated.View>;
}
export const OwnTaskCard = memo(OwnTaskCardBase);

const s = StyleSheet.create({
  body: { gap: sys.space.md },
  top: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: sys.space.sm },
  grow: { flex: 1 },
  // The facts stand 4 apart, as in the card of the Zadaci family: the rows are one group.
  facts: { gap: 7 },
  bottomRow: { flexDirection: 'row', alignItems: 'center', gap: 10, paddingTop: sys.space.md,
    borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: sys.color.line },
  bottomStacked: { flexDirection: 'column', alignItems: 'flex-start' },
  capacity: { flexDirection: 'row', alignItems: 'center', gap: 6, flexShrink: 0 },
  footRow: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md, marginHorizontal: layout.card, paddingRight: 0,
    borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: sys.color.line },
  footPress: { flex: 1, flexDirection: 'row', alignItems: 'center', gap: sys.space.xs, minHeight: 52 },
  footOn: { color: sys.color.green },
  footOff: { color: sys.color.muted },
  capacityFraction: { fontWeight: '600', color: sys.color.ink, fontSize: 14, flexShrink: 1 },
});
