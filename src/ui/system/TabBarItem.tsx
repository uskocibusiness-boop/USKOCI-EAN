import { useEffect, useRef, useState, type ReactNode } from 'react';
import { Animated, Easing, StyleSheet, View, type TextProps, type ViewStyle } from 'react-native';
import { T } from '../Text';
import { Glyph, type GlyphName } from './Glyph';
import { useReducedMotion } from './motion';
import { sys } from './tokens';

/**
 * Navigation chrome with a consistent icon meaning across selected and unselected variants.
 * Marker, label and accessibility state establish the current location.
 * Existing native-driver selection transitions, measured labels and accessibility semantics remain.
 */
// A stable frame keeps labels aligned when the selected stroke changes.
export const TAB_ICON = 33;
export const TAB_LABEL_GAP = 2;
export const TAB_ITEM_PADDING = 2;
export const TAB_ITEM_TOP = 4;
export const TAB_ITEM_BOTTOM = 4;
export const TAB_BAR_PADDING = 4;
export const TAB_CAPSULE = 16;
type TabKind = 'home' | 'map' | 'agreements' | 'chat';
const TAB_SYMBOL = {
  home: 'home', map: 'tasks', agreements: 'agreements', chat: 'messages',
} as const satisfies Record<TabKind, GlyphName>;

/** A quiet white bar; the navigator owns its external margin and safe-area clearance. */
export const tabBarSurface = {
  backgroundColor: sys.navigation.background,
  borderColor: sys.navigation.line, borderWidth: 1, borderTopWidth: 1,
  borderRadius: 24, padding: TAB_BAR_PADDING,
  elevation: 0, shadowOpacity: 0,
} satisfies ViewStyle;

/**
 * The button owns one symbol, its label and padding. Include both surface edges
 * and measured text, rather than relying on the navigator's duplicate icon hosts.
 * Labels remain scalable/untruncated, and their actual second line grows the bar.
 */
export function tabBarHeight(labelHeight: number, barPadding: number): number {
  return Math.max(56, Math.ceil(TAB_ICON + TAB_LABEL_GAP + TAB_ITEM_TOP + TAB_ITEM_BOTTOM + barPadding * 2 + labelHeight + 2));
}

const EASE_OUT = Easing.bezier(...sys.motion.easeOut);

/**
 * 1 while `selected` and 0 while not, and the value follows a change over the toggle token on the native driver. Nothing is
 * started when the component first mounts (the value is already right), and under reduced motion a change is set at once.
 */
function useSelection(selected: boolean): Animated.Value {
  const reduced = useReducedMotion();
  const [value] = useState(() => new Animated.Value(selected ? 1 : 0));
  const mounted = useRef(false);
  useEffect(() => {
    const target = selected ? 1 : 0;
    if (reduced) { value.setValue(target); return; }
    if (!mounted.current) { mounted.current = true; return; }
    const run = Animated.timing(value, { toValue: target, duration: sys.motion.toggle, easing: EASE_OUT, useNativeDriver: true });
    run.start();
    return () => run.stop();
  }, [selected, reduced, value]);
  return value;
}

// Animate only the mint background. Text and image keep their layout and
// the navigator's Press remains the only touch and accessibility target.
export function TabGlyph({ kind, selected }: { kind: TabKind; selected: boolean }) {
  const shown = useSelection(selected);
  return <View testID="tab-glyph" accessible={false} accessibilityElementsHidden importantForAccessibility="no-hide-descendants" style={s.glyph}>
    <Animated.View testID="tab-capsule" pointerEvents="none" style={[s.capsule, { opacity: shown }]} />
    <Glyph name={TAB_SYMBOL[kind]} size={25} tone={selected ? 'green' : 'muted'} strong={selected} />
  </View>;
}

/**
 * The name under the symbol uses a contrast-safe navigation pair. Never shrunk and never cut; the person's
 * text size decides, and `onTextLayout` hands the measured lines on so the bar's height can follow.
 */
export function TabLabel({ children, selected, onTextLayout }: { children: ReactNode; selected: boolean; onTextLayout?: TextProps['onTextLayout'] }) {
  return <T variant="navLabel" onTextLayout={onTextLayout}
    style={[s.label, { color: selected ? sys.navigation.foreground : sys.navigation.muted, fontWeight: selected ? '600' : '500' }]}>{children}</T>;
}

const s = StyleSheet.create({
  capsule: { ...StyleSheet.absoluteFill, borderRadius: TAB_CAPSULE, backgroundColor: sys.navigation.selected },
  glyph: { width: 52, maxWidth: '100%', height: TAB_ICON, alignItems: 'center', justifyContent: 'center' },
  label: { textAlign: 'center', marginTop: TAB_LABEL_GAP },
});
