import type { ReactNode } from 'react';
import { StyleSheet, View, type LayoutChangeEvent } from 'react-native';
import { Press } from '../../Press';
import { T } from '../../Text';
import { Glyph } from '../../system/Glyph';
import { ChromeIconButton } from '../../system/ScreenChrome';
import { Surface } from '../../system/Surface';
import { sys } from '../../system/tokens';
import { FILTERS_HINT, filtersSpoken } from './discoveryWords';
import Animated, { useAnimatedStyle, type SharedValue } from 'react-native-reanimated';
import { capsuleCollapse, chromeJoin } from './discoveryChrome';

/** The bar's distance from the top of the map. */
export const BAR_TOP = sys.space.md;
/** Any back or context-clear action remains a separate 48 dp target. */

/** V17 scopes lead the map toolbar; the adjacent control opens existing search and filters.
 * Notices remain outside that measurement so permission/error feedback never moves the sheet stops.
 */
export function DiscoverySearchBar({ where, onBack, onClearWhere, filters, onLayout, onSearchLayout, motion, modes, chips, below }: {
  /** Active search/area; wraps when needed. Null when nothing is applied. */ where: string | null;
  onBack?: () => void;
  /** Optional direct reset for the active place/query, beside its context. */
  onClearWhere?: () => void;
  /** The primary map control and its active condition count. */
  filters?: { count: number; onPress: () => void };
  /** The lower edge of the filter surface and its capsules from the top of the map: where the list stops when it is all the way up. */
  onLayout: (bottom: number) => void;
  onSearchLayout?: (bottom: number) => void;
  motion?: { sheetTop: SharedValue<number>; offset: SharedValue<number>; compactTop: number; capsules: number; hidden: boolean };
  /** Quick criteria under the scopes. Omitted while a selected pin's card owns the map; otherwise part of the measured edge. */
  chips?: ReactNode;
  /** Original map/globe scope controls; quick criteria remain below them. */
  modes: ReactNode;
  /** Floats over the map under the capsules: a notice. Not part of the measured edge. */
  below?: ReactNode;
}) {
  const measure = (event: LayoutChangeEvent) => {
    const { y, height } = event.nativeEvent.layout;
    onLayout(Math.ceil(BAR_TOP + y + height));
  };
  const backing = useAnimatedStyle(() => {
    if (!motion) return { opacity: 0 };
    const joined = chromeJoin(motion.sheetTop.value, motion.compactTop, motion.capsules);
    return { opacity: joined, transform: [{ translateY: -capsuleCollapse(motion.offset.value, motion.capsules) * joined }] };
  });
  const capsules = useAnimatedStyle(() => {
    if (!motion) return {};
    const collapse = capsuleCollapse(motion.offset.value, motion.capsules)
      * chromeJoin(motion.sheetTop.value, motion.compactTop, motion.capsules);
    return { transform: [{ translateY: -collapse }] };
  });
  return <>
    {motion ? <Animated.View testID="discovery-chrome-backing" pointerEvents="none" accessible={false}
      style={[s.backing, { height: motion.compactTop + motion.capsules }, backing]} /> : null}
    <View pointerEvents="box-none" style={s.bar}>
    <View testID="discovery-search-stack" pointerEvents="box-none" style={s.stack} onLayout={measure}>
      <View testID="discovery-search-row" pointerEvents="box-none" style={s.searchStack}
        onLayout={event => onSearchLayout?.(Math.ceil(BAR_TOP + event.nativeEvent.layout.y + event.nativeEvent.layout.height))}>
        <View style={s.row} pointerEvents="box-none">
          {onBack ? <Surface kind="float" style={s.roundControl}><ChromeIconButton label="Nazad" glyph="back" quiet onPress={onBack} /></Surface> : null}
          <View style={s.modesSlot}>{modes}</View>
          {filters ? <Surface kind="float" style={s.roundControl}>
            <Press testID="filters-button" accessibilityRole="button" accessibilityLabel={`Pretraga i ${filtersSpoken(filters.count).toLocaleLowerCase('sr-Latn-RS')}`}
              accessibilityHint={FILTERS_HINT} accessibilityState={{ selected: filters.count > 0 }}
              scaleTo={sys.motion.scale.button} onPress={filters.onPress} hitSlop={0} style={s.filterButton}>
              <Glyph name="filters" size={24} tone="ink" />
              {filters.count > 0 ? <View testID="filters-count" pointerEvents="none" importantForAccessibility="no-hide-descendants"
                accessibilityElementsHidden style={s.badge}><T variant="label" style={s.badgeText}>{filters.count}</T></View> : null}
            </Press>
          </Surface> : null}
        </View>
        {where ? <View style={s.contextLine}>
          <Surface kind="float" style={s.contextSurface}>
            <T testID="discovery-search-context" variant="meta" tone="muted" style={s.contextWords}>{where}</T>
            {onClearWhere ? <Press testID="clear-where" accessibilityRole="button" accessibilityLabel="Uklonite pretragu ili mesto"
              scaleTo={sys.motion.scale.row} hitSlop={0} onPress={onClearWhere} style={s.clear}><Glyph name="close" size={16} tone="muted" /></Press> : null}
          </Surface>
        </View> : null}
      </View>
      {chips ? <View testID="discovery-chips-clip" collapsable={false} style={s.chipsClip}
        pointerEvents={motion?.hidden ? 'none' : 'box-none'} accessibilityElementsHidden={!!motion?.hidden}
        importantForAccessibility={motion?.hidden ? 'no-hide-descendants' : 'auto'}>
        <Animated.View testID="discovery-collapsing-chips" style={capsules}>{chips}</Animated.View>
      </View> : null}
    </View>
    {below}
  </View></>;
}

/**
 * A line the map says under the filters: a float like the other things over the map (white, one edge, one shadow), and a polite live
 * region, so a screen reader hears it without losing its place.
 */
function MapNotice({ name, stacked = false, children }: { name: string; stacked?: boolean; children: ReactNode }) {
  return <View testID={name} accessibilityLiveRegion="polite" style={s.noticeSlot}>
    <Surface kind="float" style={stacked ? s.noticeStacked : s.notice}>{children}</Surface>
  </View>;
}

/**
 * What "Moja lokacija" says when it cannot do its one job (no permission, the location switched off, no answer in time), or while it
 * is asking: a quiet white line under the filters, with the way to settings when that is the remedy.
 */
export function NearbyNotice({ message, onSettings }: { message: string; onSettings?: () => void }) {
  return <MapNotice name="nearby-notice">
    <T variant="note" style={s.noticeText}>{message}</T>
    {onSettings ? <Press accessibilityRole="button" accessibilityLabel="Podešavanja lokacije" hitSlop={0}
      onPress={onSettings} style={s.settings}><T variant="note" style={s.settingsText}>Podešavanja</T></Press> : null}
  </MapNotice>;
}

/**
 * What "Za mene" says when the server refused it (R28: the person's work profile is not active): the switch is already back off, and this
 * line says why, once, with the one way out and a close of its own. It stays until the person closes it or asks "Za mene" again.
 */
export function ForMeNotice({ message, entry, onEntry, onClose }: { message: string; entry: string; onEntry?: () => void; onClose: () => void }) {
  // The sentence and its close share the first line; the one way out stands under the sentence, at its own left edge.
  return <MapNotice name="for-me-notice" stacked>
    <View style={s.noticeTop}>
      <T variant="note" style={s.noticeSentence}>{message}</T>
      <Press accessibilityRole="button" accessibilityLabel="Zatvorite poruku" hitSlop={0} onPress={onClose} style={s.close}>
        <Glyph name="close" size={16} tone="ink" />
      </Press>
    </View>
    {onEntry ? <Press accessibilityRole="button" accessibilityLabel={entry} hitSlop={0} onPress={onEntry} style={s.entry}>
      <T variant="note" style={s.settingsText}>{entry}</T></Press> : null}
  </MapNotice>;
}

const s = StyleSheet.create({
  backing: { position: 'absolute', top: 0, left: 0, right: 0, backgroundColor: sys.color.surface },
  chipsClip: { overflow: 'hidden' },
  bar: { position: 'absolute', top: BAR_TOP, left: 0, right: 0, gap: sys.space.sm },
  // The header and quick filters share the established measured gap.
  stack: { gap: sys.space.sm },
  row: { paddingHorizontal: sys.space.base, flexDirection: 'row', alignItems: 'center', gap: sys.space.sm },
  searchStack: { gap: sys.space.sm },
  modesSlot: { flex: 1, minWidth: 0 },
  roundControl: { borderRadius: sys.radius.pill, flexShrink: 0 },
  filterButton: { width: 48, height: 48, alignItems: 'center', justifyContent: 'center' },
  contextLine: { paddingHorizontal: sys.space.base },
  contextSurface: { flexDirection: 'row', alignItems: 'center', gap: sys.space.xs, paddingLeft: sys.space.md,
    borderRadius: sys.radius.control },
  contextWords: { flex: 1, minWidth: 0, paddingVertical: sys.space.sm },
  clear: { width: 48, minHeight: 48, alignItems: 'center', justifyContent: 'center' },
  badge: { position: 'absolute', top: -2, right: -2, minWidth: 20, minHeight: 20, paddingHorizontal: sys.space.xs,
    borderRadius: sys.radius.pill, backgroundColor: sys.color.ink, alignItems: 'center', justifyContent: 'center' },
  badgeText: { color: sys.color.onDark, fontWeight: '700', fontVariant: ['tabular-nums'] },
  noticeSlot: { marginHorizontal: sys.space.base },
  notice: { paddingHorizontal: sys.space.md, paddingVertical: sys.space.xs, flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', columnGap: sys.space.sm },
  noticeStacked: { paddingLeft: sys.space.md, paddingRight: sys.space.xs, paddingBottom: sys.space.xs },
  noticeTop: { flexDirection: 'row', alignItems: 'flex-start', columnGap: sys.space.sm },
  noticeSentence: { color: sys.color.ink, flex: 1, minWidth: 0, paddingTop: sys.space.md },
  entry: { alignSelf: 'flex-start', minHeight: 48, justifyContent: 'center', paddingRight: sys.space.sm },
  noticeText: { color: sys.color.ink, flexGrow: 1, flexBasis: 180, paddingVertical: sys.space.sm },
  settings: { minHeight: 48, justifyContent: 'center', paddingHorizontal: sys.space.sm },
  settingsText: { color: sys.color.ink, fontWeight: '600' },
  // The close of a notice: a full 48 square at its end, the glyph at its centre.
  close: { width: 48, minHeight: 48, alignItems: 'center', justifyContent: 'center' },
});
