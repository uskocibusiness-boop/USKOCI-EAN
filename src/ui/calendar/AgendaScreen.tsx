import { useEffect, useMemo, useReducer, useRef, useState, type ReactNode } from 'react';
import { RefreshControl, ScrollView, StyleSheet, View, useWindowDimensions, type ScrollViewInstance } from 'react-native';
import type { WorkerCalendarEvent } from '../../contracts/workerCalendar';
import { DOGOVORENA_ZONA } from '../../lib/dogovorenoVreme';
import { zonaTelefona } from '../../lib/vreme';
import { T } from '../Text';
import { DetailTopBar } from '../system/DetailTopBar';
import { FactArt } from '../system/FactArt';
import { layout } from '../system/layout';
import { ListRow } from '../system/ListRow';
import { Screen } from '../system/Screen';
import { Segmented } from '../system/Segmented';
import { StateView } from '../system/StateView';
import { useLayoutClass } from '../system/textScale';
import { sys } from '../system/tokens';
import { plural } from '../system/plural';
import { ROLE_TONES } from './roleTone';
import { usePullRefresh } from '../system/usePullRefresh';
import { V2Action } from '../v2/V2Action';
import { QuietReadState } from '../v2/QuietReadState';
import { AgendaRow, type EntryFace } from './AgendaRow';
import { agendaCoverage, type AgendaAgreement } from './agenda';
import { CALENDAR_VIEWS, dayLabel, daySpoken, dayDots, periodTitle, stepDay, type CalendarView } from './calendarViews';
import { LooseBar, LooseSheet } from './LooseTerms';
import { MonthView } from './MonthView';
import { monthGrid } from './months';
import { LegendButton, PeriodHeader, TodayButton } from './PeriodControls';
import { EMPTY_DAY, buildPlanner, entriesByDay, overlapNotes, type PlannerEntry } from './planner';
import { inWindow, plannerWindow, type PlannerWindow } from './serbianDays';
import { WeekStrip, type StripDay } from './WeekStrip';
import { useWeekSwipe } from './weekSwipe';
import { weekDates } from './calendarPresentation';

export type AgendaSchedule = { state: 'loading' } | { state: 'error'; message: string | null }
  | { state: 'ready'; events: readonly WorkerCalendarEvent[] };
export type AgendaList = { state: 'loading' } | { state: 'error' } | { state: 'ready'; agreements: readonly AgendaAgreement[] };
const NO_EVENTS: readonly WorkerCalendarEvent[] = [];
const VIEW_OPTIONS = CALENDAR_VIEWS.map(({ key, label }) => ({ key, label }));
const LOADING = <QuietReadState art="calendar" title="Učitavamo raspored…" body="Proveravamo dogovorene termine za izabrani period." />;

/** V17: the week strip and the chosen day's readable agenda share the existing planner.
 * Month and day selection remain available; no overlapping absolute blocks or second schedule reader.
 * Unknown/failed reads remain distinct from a known empty day. The route owns dates, data and navigation.
 */
export function AgendaScreen({ selected, today, schedule, list, readWindow, refreshing, retrying = false, initialView = 'week',
  onSelect, onBack, onRefresh, onRetry, onRetryList, onOpen, onProposeTerm, onPreviousAgreements, photo, phoneZone = zonaTelefona(), now,
  periodsFailed = false }: {
  selected: string; today: string; schedule: AgendaSchedule; list: AgendaList;
  /** The window of weeks the schedule was read for (`plannerWindow`); the month of the chosen day when left out. Everything outside it is unknown, not empty. */
  readWindow?: PlannerWindow;
  /** A pull re-reads every source while what is on screen stays. */ refreshing: boolean;
  /** The schedule is being read again after an error. */ retrying?: boolean;
  /** The view the screen opens on (the approved week overview by default). */ initialView?: CalendarView;
  onSelect: (day: string) => void; onBack: () => void; onRefresh: () => void;
  /** Read everything again after the schedule failed. */ onRetry: () => void;
  /** Read the Dogovori again after they failed (the schedule did not). */ onRetryList: () => void;
  onOpen: (agreementId: string) => void;
  /** "Predloži termin" for a Dogovor that has none: the form of Izmene Dogovora that proposes one. Without it nothing offers the command. */
  onProposeTerm?: (agreementId: string) => void;
  /** Opens previous collaborations in Dogovori; never a second cross-domain archive. */
  onPreviousAgreements?: () => void;
  /** The face of the other person in a Dogovor, read by the route (a data client); the letters of their name stand in without it. */
  photo?: EntryFace;
  phoneZone?: string; now?: Date;
  /** FA-071: the read of my own marked times failed. The view says so and offers to try again (`onRetryList` reads them too); it never
   *  presents their absence as "no term". */
  periodsFailed?: boolean;
}) {
  const { width } = useWindowDimensions();
  const { stacked } = useLayoutClass();
  // At 320 dp or a large text size (the layout class says it, and a gallery can ask for it) the bar has no room for "Danas" beside the legend:
  // it stands under the period instead.
  const narrow = width < 360 || stacked;
  const [view, setView] = useState<CalendarView>(initialView);
  const [loosePanel, setLoosePanel] = useState(false);

  // Current status of today's actual agreements follows the minute; this does not read the server.
  const live = now === undefined && selected === today;
  const [, tick] = useReducer((count: number) => count + 1, 0);
  useEffect(() => {
    if (!live) return;
    const timer = setInterval(tick, 60_000);
    return () => clearInterval(timer);
  }, [live]);
  // "U toku" is judged at the minute, so the planner is not rebuilt on every render.
  const minute = Math.floor((now ?? new Date()).getTime() / 60_000);
  const clock = useMemo(() => now ?? new Date(minute * 60_000), [now, minute]);

  // The planner draws what the schedule was read for: by default the month the chosen day is in, as whole weeks.
  const month = selected.slice(0, 7);
  const reach = useMemo(() => readWindow ?? plannerWindow(`${month}-01`), [readWindow, month]);
  const events = schedule.state === 'ready' ? schedule.events : NO_EVENTS;
  const agreements = list.state === 'ready' ? list.agreements : null;
  const planner = useMemo(() => buildPlanner({ events, agreements, from: reach.from, to: reach.to, now: clock }),
    [events, agreements, reach.from, reach.to, clock]);
  const ready = schedule.state === 'ready';
  const coverage = agreements ? agendaCoverage(agreements, events) : 'full';
  const zoneNote = phoneZone !== DOGOVORENA_ZONA;
  // What failed. A source that failed is said, and a day it could have filled is never called empty.
  const dogovoriFailed = list.state === 'error', dogovoriSilent = !!agreements && coverage === 'unknown';
  const dogovoriPending = ready && list.state === 'loading';
  const partial = ready && (dogovoriFailed || dogovoriSilent);
  const periodsMissing = ready && periodsFailed && !partial;

  // The Dogovori of each day the view shows and the planner has read.
  const days = useMemo(() => weekDates(selected), [selected]);
  const shown = useMemo(() => view === 'month' ? monthGrid(month).flat().filter(cell => cell.inMonth).map(cell => cell.day) : view === 'week' ? days : [selected],
    [view, month, days, selected]);
  const byDay = useMemo(() => ready ? entriesByDay(planner.placed, shown.filter(day => inWindow(day, reach))) : null, [ready, planner, shown, reach]);
  const chosenKnown = !!byDay && inWindow(selected, reach);
  const dayEntries = useMemo<readonly PlannerEntry[]>(() => byDay?.[selected] ?? [], [byDay, selected]);
  // What the view's own entries are, to say "empty" only when every read it depends on has settled.
  const nothing = dayEntries.length === 0;
  const loose = ready ? planner.loose : [];

  // Pressing the bar of the Dogovori without a term: the form that proposes one when there is just that one and it may ask; the list otherwise.
  const soleProposal = loose.length === 1 && loose[0].proposesTerm && onProposeTerm ? loose[0] : null;
  const openLoose = () => { if (soleProposal && onProposeTerm) onProposeTerm(soleProposal.id); else setLoosePanel(true); };

  const swipe = useWeekSwipe(step => onSelect(stepDay(view, selected, step)));
  const pull = usePullRefresh(onRefresh, refreshing);
  const step = (direction: -1 | 1) => onSelect(stepDay(view, selected, direction));

  const scroller = useRef<ScrollViewInstance>(null);
  useEffect(() => { scroller.current?.scrollTo({ y: 0, animated: false }); }, [view, selected]);

  const row = (entry: PlannerEntry, day: string, overlap: string | null): ReactNode =>
    <AgendaRow key={entry.key} entry={entry} day={day} onOpen={item => onOpen(item.id)} overlap={overlap} zoneNote={zoneNote} photo={photo} />;

  // The words under the controls when only what the schedule says is shown: the Dogovori did not load (it can be tried again) or came
  // without saying whether they have an exact term (trying again would not change that).
  const notice = partial ? <View style={s.partial}>
    <View style={s.partialLines}><T variant="note" tone="muted">{nothing ? 'Nema termina u kojima uskačete.' : 'Učitani su samo termini u kojima uskačete.'}</T></View>
    {dogovoriFailed ? <V2Action label="Pokušajte ponovo" kind="quiet" compact onPress={onRetryList} /> : null}
  </View> : periodsMissing ? <View style={s.partial}>
    <View style={s.partialLines}><T variant="note" tone="muted">Vaša označena vremena trenutno nisu učitana.</T></View>
    <V2Action label="Pokušajte ponovo" kind="quiet" compact onPress={onRetryList} />
  </View> : dogovoriPending && !nothing ? <View accessibilityLiveRegion="polite" style={s.partial}>
    <T variant="note" tone="muted">Još učitavamo Vaše Dogovore. Za sada se vide termini u kojima uskačete.</T>
  </View> : null;
  // Never say a view is empty before every read it depends on has settled.
  const waiting = schedule.state === 'loading' || (ready && (!chosenKnown || (nothing && list.state === 'loading')));
  const failed = schedule.state === 'error' ? <StateView kind="error" art="calendar" title="Raspored nije učitan."
    body={schedule.message ?? 'Proverite vezu pa pokušajte ponovo.'} primary={{ label: 'Pokušajte ponovo', onPress: onRetry, disabled: retrying }} /> : null;
  const stateOf = failed ?? (waiting ? LOADING : null);

  const stripDays = useMemo<StripDay[]>(() => days.map(day => {
    const entries = byDay?.[day];
    return { day, dots: entries ? dayDots(entries) : null, spoken: daySpoken(day, entries ?? [], { today, now: clock }) };
  }), [days, byDay, today, clock]);

  const overlaps = useMemo(() => overlapNotes(dayEntries), [dayEntries]);
  const incomplete = partial || periodsMissing || dogovoriPending;
  const agenda = <View testID="selected-day-agenda" style={s.dayList}>
    <View style={s.agendaHeading}>
      <T variant="heading" accessibilityRole="header" style={s.dayTitle}>{dayLabel(selected, today, clock)}</T>
      {!stateOf && !incomplete ? <T variant="meta" tone="muted">{plural(dayEntries.length, 'saradnja', 'saradnje', 'saradnji')}</T> : null}
    </View>
    {stateOf ?? <>
      {notice}
      {dayEntries.length ? <View style={s.cards}>{dayEntries.map(entry => row(entry, selected, overlaps.get(entry.key) ?? null))}</View>
        : !incomplete ? <T variant="note" tone="muted">{EMPTY_DAY}</T> : null}
    </>}
  </View>;
  const legend = view === 'day' ? null : <View style={s.roleLegend} accessibilityLabel="Uloge u rasporedu">
    {([['requester', 'Moji zadaci'], ['worker', 'Uskačem']] as const).map(([role, label]) => <View key={role} style={s.roleKey}>
      <View style={[s.roleDot, { backgroundColor: ROLE_TONES[role].front }]} /><T variant="meta" tone="muted">{label}</T>
    </View>)}
  </View>;
  const body = <View {...swipe} style={s.stack}>
    {view === 'month' ? <MonthView month={month} selected={selected} today={today} now={clock} byDay={byDay} onSelect={onSelect} />
      : view === 'week' ? <WeekStrip days={stripDays} selected={selected} today={today} onSelect={onSelect} /> : null}
    {legend}
    {agenda}
    {loose.length ? <LooseBar count={loose.length} hint={soleProposal ? 'Otvara predlog termina' : 'Otvara spisak'} onPress={openLoose} /> : null}
  </View>;

  const here = selected === today;
  const goToday = <TodayButton here={here} onPress={() => onSelect(today)} />;
  return <>
    <Screen kind="detail" scroll={false} contentStyle={s.screenBody}
      header={<DetailTopBar title="Moj raspored" onBack={onBack} right={<View style={s.controls}>{narrow ? null : goToday}<LegendButton /></View>} />}>
      <View style={s.page}>
        <View style={s.fixed}>
          <Segmented appearance="underline" equal options={VIEW_OPTIONS} value={view} onChange={setView} />
          <PeriodHeader view={view} title={periodTitle(view, selected, today, clock)} zoneNote={zoneNote} below={narrow ? <View style={s.todayLine}>{goToday}</View> : undefined}
            onPrevious={() => step(-1)} onNext={() => step(1)} onRefresh={onRefresh} />
        </View>
        <ScrollView ref={scroller} style={s.fill} contentContainerStyle={s.content} keyboardShouldPersistTaps="handled"
          refreshControl={<RefreshControl refreshing={pull.refreshing} onRefresh={pull.onRefresh} tintColor={sys.color.green} colors={[sys.color.green]} />}>
          {body}
          {onPreviousAgreements ? <View style={s.foot}>
            <ListRow leading={<FactArt kind="document" size={32} />} title="Prethodne saradnje" accessibilityLabel="Prethodne saradnje" last onPress={onPreviousAgreements} />
          </View> : null}
        </ScrollView>
      </View>
    </Screen>
    {loosePanel ? <LooseSheet entries={loose} onOpen={onOpen} onProposeTerm={onProposeTerm} onClose={() => setLoosePanel(false)} /> : null}
  </>;
}

const s = StyleSheet.create({
  // The screen's own bottom padding goes into the scroll, so the list reaches the bottom edge before it is cut.
  screenBody: { paddingBottom: 0 },
  page: { flex: 1, gap: layout.group },
  fixed: { gap: layout.group },
  fill: { flex: 1 },
  content: { gap: layout.section, paddingBottom: layout.zone },
  controls: { flexDirection: 'row', alignItems: 'center', gap: sys.space.xs },
  // "Danas" under the period at a large text size: its own line, as wide as its word.
  todayLine: { flexDirection: 'row' },
  stack: { gap: layout.group },
  dayList: { gap: layout.group },
  agendaHeading: { flexDirection: 'row', flexWrap: 'wrap', alignItems: 'baseline', justifyContent: 'space-between', gap: sys.space.sm },
  dayTitle: { flexShrink: 1, minWidth: 0 },
  roleLegend: { flexDirection: 'row', flexWrap: 'wrap', gap: sys.space.lg },
  roleKey: { flexDirection: 'row', alignItems: 'center', gap: sys.space.xs },
  roleDot: { width: 7, height: 7, borderRadius: 4 },
  cards: { gap: sys.space.md },
  partial: { flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', columnGap: sys.space.sm },
  partialLines: { flexShrink: 1, gap: sys.space.xs },
  foot: { marginTop: sys.space.sm },
});
