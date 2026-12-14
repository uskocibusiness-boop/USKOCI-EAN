import type { ReactNode } from 'react';
import { RefreshControl, ScrollView, StyleSheet, View } from 'react-native';
import { FactArt } from '../system/FactArt';
import type { HomeSnapshot, HomeTarget } from '../../data/homeSnapshot';
import { ScreenHeader } from '../system/ScreenHeader';
import { Press } from '../Press';
import { ListRow } from '../system/ListRow';
import { Screen } from '../system/Screen';
import { Section } from '../system/Section';
import { Surface } from '../system/Surface';
import { layout } from '../system/layout';
import { SkeletonList } from '../system/Skeleton';
import { T } from '../Text';
import { V2Action } from '../v2/V2Action';
import { TaskCard } from '../v2/TaskCard';
import { TaskPublisherPortrait } from '../v2/TaskPublisherPortrait';
import { OwnTaskCard } from '../v2/OwnTaskCard';
import { ApplicationCard } from '../v2/ApplicationFace';
import { AgreementTaskCard } from '../agreements/AgreementTaskCard';
import { sys } from '../system/tokens';
import { useLayoutClass, useWindowRoom } from '../system/textScale';
import { usePullRefresh } from '../system/usePullRefresh';
import { HomeLaunchArt } from './HomeLaunchArt';
import { HowItWorks } from './HowItWorks';

/** Two main actions, the carousels and the account's work-profile entry.
 * "Čeka Vas" was removed by the owner (2026-11-20); failures retain explicit recovery. One account owns both roles.
 */
export type HomePresentationProps = {
  /** Only the focused live route starts decorative motion; galleries stay still. */
  active?: boolean;
  home: HomeSnapshot | null; loading: boolean; refreshing: boolean; error: boolean;
  /**
   * The last read failed but what is on screen is the last one that worked (the route keeps it through a failed re-read): the
   * screen says so in one line and keeps the content (R31). `error` is the other case, where there is nothing to show.
   */
  stale?: boolean;
  /** Internal galleries supply the same chrome with an inert bell; the live header remains the default. */
  header?: ReactNode;
  /** Account-owned AI conversations, read separately from tasks and decisions. */
  intakeResume?: ReactNode;
  onPublish: () => void; onEarn: () => void; onProfile: () => void; onOpen: (target: HomeTarget) => void;
  /** WI-51: Zadaci with "Za mene" already on; without it the section opens all Zadaci. */
  onForMe?: () => void;
  /**
   * What waits for my rating. With the one Dogovor's id (the Dogovori read already gave it) the route opens that
   * rating; with null — several, or none known — it opens Dogovori, where each one waits (critique A1, 2026-09-24).
   */
  onRatings: (agreementId: string | null) => void;
  onMyTasks: () => void; onMyApplications: () => void; onRefresh: () => void;
  onAgreements?: () => void;
  workProfileRead?: HomeOptionalRead;
};

type HomeOptionalRead = { loading: boolean; refreshing: boolean; error: boolean; stale: boolean; onRetry: () => void };

/** The work-profile read recovers independently from the account's core overview. */
function WorkProfileReadState({ state }: { state?: HomeOptionalRead }) {
  // Loading says nothing: the rows above already stand in their place (owner, 26.11.2026: less text). Only a failed read speaks.
  if (!state || !state.error && !state.stale) return null;
  return <View testID="home-worker-read" style={s.recovery}>
    <T variant="note" tone="muted" accessibilityRole={state.error || state.stale ? 'alert' : undefined}>
      {state.stale ? 'Radni profil nije osvežen.' : 'Radni profil trenutno nije učitan.'}
    </T>
    {state.error || state.stale || state.refreshing ? <V2Action kind="quiet" compact tone="neutral" label="Osvežite radni profil"
      loading={state.refreshing} disabled={state.loading || state.refreshing} onPress={state.onRetry} /> : null}
  </View>;
}

/** Illustrations identify the two intentions; text and touch area grow independently. */
const DOOR_ART = 48;

/** Equal intentions, without a persistent account role. Large text uses full-width rows. */
function StartActions({ onPublish, onEarn }: { onPublish: () => void; onEarn: () => void }) {
  const { stacked } = useLayoutClass();
  return <View testID="home-intentions" style={[s.actions, stacked && s.actionsStacked]}>
    <Press accessibilityRole="button" accessibilityLabel="Objavi zadatak" onPress={onPublish} scaleTo={sys.motion.scale.row} style={[s.door, stacked && s.doorStacked]}>
      <View style={[s.doorMain, stacked && s.doorMainStacked]}>
        <HomeLaunchArt kind="publish" size={DOOR_ART} />
        <T variant="heading" style={[s.doorTitle, stacked && s.doorTitleStacked]}>{stacked ? 'Objavi zadatak' : 'Objavi\nzadatak'}</T>
      </View>
    </Press>
    <Press accessibilityRole="button" accessibilityLabel="Uskoči i zaradi" onPress={onEarn} scaleTo={sys.motion.scale.row} style={[s.door, stacked && s.doorStacked]}>
      <View style={[s.doorMain, stacked && s.doorMainStacked]}>
        <HomeLaunchArt kind="discover" size={DOOR_ART} />
        <T variant="heading" style={[s.doorTitle, stacked && s.doorTitleStacked]}>{stacked ? 'Uskoči i zaradi' : 'Uskoči\ni zaradi'}</T>
      </View>
    </Press>
  </View>;
}


/**
 * The first read has a calm, truthful status after the two stable actions.
 */
const INITIAL_READ_HEIGHT = sys.type.heading.lineHeight + layout.group + layout.rowMin * 2;
function HomeInitialLoading() {
  // Reserve space for the first cards without suggesting a specific appointment.
  return <View testID="home-initial-loading" accessibilityLiveRegion="polite" style={s.initialLoading}>
    <SkeletonList variant="record" count={2} foot label="Učitavamo Vaš pregled" />
  </View>;
}

/** How much of the next carousel card shows at the edge, so it is clear the row scrolls. */
const CAROUSEL_PEEK = 44;

export function HomePresentation(p: HomePresentationProps) {
  const home = p.home;
  const { stacked } = useLayoutClass();
  // A carousel card fills the screen less a glimpse of the next one, on every phone width (never wider than a comfortable reading card).
  const { width: screenWidth } = useWindowRoom();
  const cardWidth = { width: Math.round(Math.min(420, Math.max(260, screenWidth - 2 * layout.gutter - CAROUSEL_PEEK))) };
  // A carousel with one card has nothing to glimpse: that card takes the whole width.
  const widthFor = (count: number) => count === 1 ? { width: Math.round(screenWidth - 2 * layout.gutter) } : cardWidth;
  // A row that was already here when the screen opened has nothing to tell you by sliding in; only a genuinely new one moves,
  // and each list remembers what it has already shown. The first rows after the initial read are news and arrive once (B1).
  const profile = home?.workerProfile?.kind === 'known' ? home.workerProfile.value : null;
  const setupProfile = !!profile && (profile.state === 'NONE' || profile.state === 'DRAFT');
  const recovery = p.stale ? 'stale' as const : home?.partial && !p.loading ? 'partial' as const
    : p.error && !home ? 'failed' as const : null;
  // The pull spinner is for a pull. "Osvežite pregled" has a spinner of its own, and no read the route starts by itself may raise the white
  // disc of Android's pull at the top of the screen (the owner's phone, 8 Oct 2026).
  const pull = usePullRefresh(p.onRefresh, p.refreshing);
  return <><Screen kind="root" background="wash" header={p.header ?? <ScreenHeader title="Početna" onProfile={p.onProfile} />}
    contentStyle={{ paddingBottom: 100 }}
    refreshControl={<RefreshControl refreshing={pull.refreshing} onRefresh={pull.onRefresh} tintColor={sys.color.green} colors={[sys.color.green]} />}>
    {recovery ? <Surface kind="note" testID="home-recovery" style={s.recovery}>
      <T accessibilityRole="alert" variant="note">{recovery === 'stale' ? 'Nema veze. Prikazano je poslednje učitano.'
        : recovery === 'partial' ? 'Deo pregleda trenutno nije učitan.' : 'Pregled nije učitan. Proverite vezu i pokušajte ponovo.'}</T>
      <V2Action label="Osvežite pregled" kind="secondary" compact loading={p.refreshing} disabled={p.loading || p.refreshing} onPress={p.onRefresh} />
    </Surface> : null}
    <StartActions onPublish={p.onPublish} onEarn={p.onEarn} />

    {home?.agreementItems && home.agreementItems.length > 0 ? <Section title="Dogovoreno"
      action={{ label: 'Svi dogovori', onPress: p.onAgreements ?? (() => p.onRatings(null)) }}>
      <ScrollView horizontal nestedScrollEnabled showsHorizontalScrollIndicator={false}
        contentContainerStyle={s.carousel} style={s.carouselScroll}>
        {home.agreementItems.map((item, index) => <View key={item.id} style={[s.carouselCard, widthFor(home.agreementItems?.length ?? 0)]}>
          {/* One card style everywhere (owner, 25.11.2026): the same Dogovor card as on the Dogovori screen. */}
          <AgreementTaskCard group={{ key: item.id, items: [item] }} index={index} animate={false} stale={!!p.stale}
            onOpen={group => p.onOpen({ kind: 'AGREEMENT', agreementId: group.items[0].id })}
            onRate={row => p.onRatings(row.id)} />
        </View>)}
      </ScrollView>
    </Section> : null}

    {home?.opportunityItems && home.opportunityItems.length > 0 ? <Section title="Za mene"
      action={p.onForMe ? { label: 'Sve za mene', onPress: p.onForMe } : { label: 'Svi zadaci', onPress: p.onEarn }}>
      <ScrollView horizontal nestedScrollEnabled showsHorizontalScrollIndicator={false}
        contentContainerStyle={s.carousel} style={s.carouselScroll}>
        {home.opportunityItems.map(item => <View key={item.id} style={[s.carouselCard, widthFor(home.opportunityItems?.length ?? 0)]}>
          <TaskCard item={item} portrait={<TaskPublisherPortrait item={item} size={40} />}
            onOpen={() => p.onOpen({ kind: 'OPPORTUNITY', needId: item.id })} />
        </View>)}
      </ScrollView>
    </Section> : null}

    {home?.ownTaskItems && home.ownTaskItems.length > 0 ? <Section title="Moji zadaci"
      action={{ label: 'Svi zadaci', onPress: p.onMyTasks }}>
      <ScrollView horizontal nestedScrollEnabled showsHorizontalScrollIndicator={false}
        contentContainerStyle={s.carousel} style={s.carouselScroll}>
        {home.ownTaskItems.map(item => <View key={item.id} style={[s.carouselCard, widthFor(home.ownTaskItems?.length ?? 0)]}>
          <OwnTaskCard item={item}
            onOpen={() => p.onOpen({ kind: 'NEED', needId: item.id })}
            onApplications={() => p.onOpen({ kind: 'CANDIDATES', needId: item.id })} />
        </View>)}
      </ScrollView>
    </Section> : null}

    {home?.applicationItems && home.applicationItems.length > 0 ? <Section title="Moje prijave"
      action={{ label: 'Sve prijave', onPress: p.onMyApplications }}>
      <ScrollView horizontal nestedScrollEnabled showsHorizontalScrollIndicator={false}
        contentContainerStyle={s.carousel} style={s.carouselScroll}>
        {home.applicationItems.map(row => <View key={row.prijavaId} style={[s.carouselCard, widthFor(home.applicationItems?.length ?? 0)]}>
          <ApplicationCard row={row}
            onTask={() => p.onOpen({ kind: 'APPLICATION', applicationId: row.prijavaId })}
            onAgreement={() => row.dogovorId ? p.onOpen({ kind: 'AGREEMENT', agreementId: row.dogovorId }) : p.onOpen({ kind: 'APPLICATION', applicationId: row.prijavaId })}
            onWithdraw={() => p.onOpen({ kind: 'APPLICATION', applicationId: row.prijavaId })}
            onReview={() => p.onOpen({ kind: 'APPLICATION', applicationId: row.prijavaId })} />
        </View>)}
      </ScrollView>
    </Section> : null}

    {p.loading && !home ? null : <View style={s.mineGroup}>
      <WorkProfileReadState state={p.workProfileRead} />
      {/* R20: until the work profile exists, one row says what it is for and opens its conversation. */}
      {setupProfile ? <ListRow leading={<FactArt kind="users" size={32} />} title="Podesite radni profil" subtitle="Dobijate zadatke koji Vam odgovaraju."
        onPress={() => p.onOpen({ kind: 'WORKER_PROFILE' })} accessibilityLabel="Podesite radni profil. Dobijate zadatke koji Vam odgovaraju." /> : null}
    </View>}
    {p.loading && !home ? <HomeInitialLoading /> : null}
    {home?.firstRun ? <HowItWorks stacked={stacked} /> : null}
  </Screen>
  </>;
}


const s = StyleSheet.create({
  actions: { flexDirection: 'row', alignItems: 'stretch', gap: layout.group },
  actionsStacked: { flexDirection: 'column' },
  door: {
    flex: 1,
    minWidth: 0,
    minHeight: 150,
    paddingVertical: sys.space.base,
    paddingHorizontal: sys.space.md,
    borderRadius: sys.radius.card,
    backgroundColor: '#FFFFFF',
    borderWidth: 1,
    borderColor: sys.color.line,
    shadowColor: '#000000',
    shadowOffset: { width: 0, height: 4 },
    shadowOpacity: 0.06,
    shadowRadius: 10,
    elevation: 3,
  },
  doorStacked: { flex: 0, minHeight: 88 },
  doorMain: { alignItems: 'center', justifyContent: 'center', gap: sys.space.sm },
  doorMainStacked: { flexDirection: 'row', alignItems: 'center', justifyContent: 'flex-start' },
  doorTitle: { color: sys.color.ink, textAlign: 'center', fontWeight: '500', fontSize: 20, lineHeight: 28 },
  doorTitleStacked: { flexShrink: 1, textAlign: 'left' },
  recovery: { gap: sys.space.sm, alignItems: 'flex-start' },
  initialLoading: { minHeight: INITIAL_READ_HEIGHT },
  carouselScroll: { marginHorizontal: -layout.gutter },
  carousel: { gap: layout.group, paddingVertical: sys.space.xs, paddingHorizontal: layout.gutter, alignItems: 'stretch' },
  carouselCard: { minHeight: 256, flexShrink: 0 },
  mineGroup: { gap: sys.space.sm },
});
