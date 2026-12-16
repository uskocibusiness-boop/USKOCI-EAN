import { useLayoutEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { Animated, useWindowDimensions } from 'react-native';
import { Tabs } from 'expo-router';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { TAB_BAR_PADDING, TAB_CAPSULE, TAB_ITEM_BOTTOM, TAB_ITEM_PADDING, TAB_ITEM_TOP, TabGlyph, TabLabel, tabBarHeight, tabBarSurface } from '../../../ui/system/TabBarItem';
import { useTextScale } from '../../../ui/system/textScale';
import { PorukaHost } from '../../../ui/system/Poruka';
import { useSystemReducedMotion } from '../../../hooks/useSystemReducedMotion';
import { sys } from '../../../ui/system/tokens';
import { Press } from '../../../ui/Press';
import { ZadaciBarContext, zadaciBarStyle } from '../../../ui/v2/discovery/zadaciBar';
import { ZadaciNavigationBar } from '../../../ui/v2/discovery/ZadaciNavigationBar';

/**
 * The four root destinations: Početna | Zadaci | Dogovori | Poruke (owner, 2026-09-19 / 2026-09-23). Every other screen is
 * pushed on the stack above this navigator (`(app)/_layout.tsx`), so Back returns exactly where the person came from.
 */
// The bar's selection well, familiar control symbols, scalable labels and measured height live in
// `ui/system/TabBarItem`. Selection uses native-driver opacity with Reduce Motion and cleanup.
// Root destinations switch immediately; navigation technology is not a visual restriction.
//
// Početna has its own house so the clipboard no longer sat next to a tab called Zadaci; Zadaci keeps the map it had.
const PRIMARY = { index: 'home', zadaci: 'map', dogovori: 'agreements', poruke: 'chat' } as const;
const PRIMARY_LABEL = { index: 'Početna', zadaci: 'Zadaci', dogovori: 'Dogovori', poruke: 'Poruke' } as const;
// At enlarged text, longer Serbian names earn more width instead of breaking in the middle of a word.
const LABEL_SPACE = { index: 7.5, zadaci: 6.25, dogovori: 8.5, poruke: 6.5 } as const;
type Primary = keyof typeof PRIMARY;
function isPrimary(name: string): name is Primary { return Object.hasOwn(PRIMARY, name); }
export default function TabLayout() {
  const insets = useSafeAreaInsets();
  const fontScale = useTextScale();
  const { width } = useWindowDimensions();
  const roomyLabels = fontScale >= 1.3 || width < 340;
  const measureKey = `${width}:${fontScale}`;
  // Native layout callbacks belong to the committed geometry, not a speculative render.
  const currentMeasureKey = useRef<string | null>(null);
  useLayoutEffect(() => {
    currentMeasureKey.current = measureKey;
    return () => { if (currentMeasureKey.current === measureKey) currentMeasureKey.current = null; };
  }, [measureKey]);
  const [labelMetrics, setLabelMetrics] = useState<{ key: string; heights: Partial<Record<Primary, number>> }>({ key: '', heights: {} });
  const labelHeight = Math.max(sys.type.navLabel.lineHeight * fontScale,
    ...(labelMetrics.key === measureKey ? Object.values(labelMetrics.heights) : []));
  const rememberLabelHeight = (name: string, height: number) => {
    if (!isPrimary(name) || currentMeasureKey.current !== measureKey || !Number.isFinite(height) || height <= 0) return;
    const measured = Math.ceil(height);
    setLabelMetrics(current => {
      if (current.key === measureKey && current.heights[name] === measured) return current;
      return { key: measureKey, heights: { ...(current.key === measureKey ? current.heights : {}), [name]: measured } };
    });
  };
  const reducedMotion = useSystemReducedMotion();
  // Discovery keeps the bar above ordinary map/list browsing, including FULL lists, and clears it for a selected pin
  // so the preview can sit by the safe bottom edge. Its measured height keeps ordinary cards and list ends unobscured.
  // The same motion host handles hiding and restoring the bar without changing the selected map/list state.
  const barBase = useMemo(() => ({ ...tabBarSurface, height: tabBarHeight(labelHeight, TAB_BAR_PADDING), marginHorizontal: 12, marginTop: 0,
    marginBottom: Math.max(12, insets.bottom) }), [labelHeight, insets.bottom]);
  // Keep the single navigator-owned animation object across renders without allocating a discarded value.
  const [awayValue] = useState(() => new Animated.Value(0));
  const [zadaciVisible, setZadaciVisible] = useState(false);
  const zadaciBar = useMemo(() => ({ hidden: awayValue, height: barBase.height + barBase.marginBottom, setVisible: setZadaciVisible }), [awayValue, barBase.height, barBase.marginBottom]);
  // Static inner geometry; a separate, stable host owns Discovery's translation and settled native visibility.
  const zadaciStyle = useMemo(() => ({ ...zadaciBarStyle(barBase, zadaciBar), height: barBase.height,
    bottom: barBase.marginBottom, paddingBottom: TAB_BAR_PADDING }), [barBase, zadaciBar]);
  // Where the bar's top edge is, measured from the window's bottom: the one "Poruka" (the short outcome bar) floats above it
  // on every screen of this navigator, so it never covers the bar and, where the bar is hidden, clears a flow's own footer.
  const barClearance = tabBarHeight(labelHeight, TAB_BAR_PADDING) + Math.max(12, insets.bottom);
  return <><ZadaciBarContext.Provider value={zadaciBar}><Tabs backBehavior="firstRoute" safeAreaInsets={{ bottom: 0 }}
    tabBar={props => <ZadaciNavigationBar {...props} bar={zadaciBar} visible={zadaciVisible} />}
    screenOptions={({ route, navigation }) => {
      const selected = navigation.isFocused();
      const renderLabel = ({ children }: { children: ReactNode }) => <TabLabel key={measureKey} selected={selected}
        onTextLayout={({ nativeEvent }) => rememberLabelHeight(route.name,
          Math.max(0, ...nativeEvent.lines.map(line => line.y + line.height)))}>{children}</TabLabel>;
      // Owner, 26.11.2026: the four tabs cross-fade briefly instead of snapping (none under reduced motion).
      return { headerShown: false, animation: reducedMotion ? 'none' : 'fade', sceneStyle: { backgroundColor: sys.color.ground },
      tabBarActiveTintColor: sys.navigation.foreground, tabBarInactiveTintColor: sys.navigation.muted, tabBarAllowFontScaling: true,
      tabBarLabelPosition: 'below-icon',
      tabBarLabel: renderLabel,
      // The button draws one control symbol and measured label. Skip the navigator's two focus-icon layers;
      // selection follows the originating SECTION even when a hidden detail has focus.
      tabBarIcon: () => null,
      // The highlight belongs to the illustration. Navigation stays silent (owner U10), including cancelled
      // touches and taps on the current tab. The button does not scale: a plain Pressable saves one Reanimated view per tab (B22).
      tabBarButton: ({ children, style, onPress, onLongPress, testID, 'aria-label': label }) =>
        <Press accessibilityRole="tab" accessibilityLabel={label ?? (isPrimary(route.name) ? PRIMARY_LABEL[route.name] : undefined)} accessibilityState={{ selected }}
          onPress={onPress} onLongPress={onLongPress} testID={testID} scaleTo={1} hitSlop={0}
          style={[style, { paddingHorizontal: roomyLabels ? 0 : TAB_ITEM_PADDING, paddingTop: TAB_ITEM_TOP, paddingBottom: TAB_ITEM_BOTTOM,
            borderRadius: TAB_CAPSULE, flexDirection: 'column', alignItems: 'center', justifyContent: 'center' }]}>
          {isPrimary(route.name) && <TabGlyph kind={PRIMARY[route.name]} selected={selected} />}
          {isPrimary(route.name) ? renderLabel({ children: PRIMARY_LABEL[route.name] }) : children}
        </Press>,
      tabBarItemStyle: { borderRadius: TAB_CAPSULE, overflow: 'hidden',
        flex: roomyLabels && isPrimary(route.name) ? LABEL_SPACE[route.name] : 1 },
      // The height follows the icon and the actual label height (`tabBarHeight`); no font shrinking or truncation.
      tabBarStyle: route.name === 'zadaci' ? zadaciStyle : barBase }; }}>
    <Tabs.Screen name="index" options={{ title: PRIMARY_LABEL.index, tabBarAccessibilityLabel: PRIMARY_LABEL.index }} />
    <Tabs.Screen name="zadaci" options={{ title: PRIMARY_LABEL.zadaci, tabBarAccessibilityLabel: PRIMARY_LABEL.zadaci }} />
    <Tabs.Screen name="dogovori" options={{ title: PRIMARY_LABEL.dogovori, tabBarAccessibilityLabel: PRIMARY_LABEL.dogovori }} />
    <Tabs.Screen name="poruke" options={{ title: PRIMARY_LABEL.poruke, tabBarAccessibilityLabel: PRIMARY_LABEL.poruke }} />
  </Tabs></ZadaciBarContext.Provider>
  {/* The host of the outcome bar for every screen of this navigator: screens call `poruka.show(...)` and render nothing, and it
      idles as nothing. The root stack's own screens (`dogovor/[id]`, `obavestenja`, `prijave`) lie ABOVE this navigator and
      cover it, so each of them mounts a host of its own. */}
  <PorukaHost clearance={barClearance} /></>;
}
