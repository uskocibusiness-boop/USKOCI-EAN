import { useEffect, useRef, useState, type ReactNode } from 'react';
import { Animated, Easing, StyleSheet, View, type TextProps, type ViewStyle } from 'react-native';
import Svg, { Path, Rect } from 'react-native-svg';
import { T } from '../Text';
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

/** A quiet white bar; the navigator owns its external margin and safe-area clearance. */
export const tabBarSurface = {
  backgroundColor: sys.navigation.background,
  borderColor: sys.navigation.line, borderWidth: 1, borderTopWidth: 1,
  borderRadius: 19, padding: TAB_BAR_PADDING,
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
/** V30 (owner, 15.12.2026): flat 24x24 navigation symbols, stroke 1.85, colour follows the selection. */
const V30_ICON: Record<TabKind, (color: string) => ReactNode> = {
  home: color => <><Path d="M3.25 10.25 12 3.65l8.75 6.60" stroke={color} /><Path d="M5.8 9.45v9.20c0 1.05.82 1.85 1.85 1.85h8.70c1.03 0 1.85-.80 1.85-1.85v-9.2" stroke={color} /><Path d="M9.55 20.5v-6.2h4.9v6.2" stroke={color} /></>,
  map: color => <><Rect x="4.6" y="3.35" width="14.8" height="17.3" rx="2.6" stroke={color} /><Path d="m7.95 9.25 1.45 1.5 2.45-2.65M13.45 9.7h3.15" stroke={color} /><Path d="m7.95 15.25 1.45 1.5 2.45-2.65M13.45 15.7h3.15" stroke={color} /></>,
  // Geometry adapted from Lucide "handshake" (ISC licence), as delivered in the V30 package.
  agreements: color => <><Path d="M3.2 4h7.2" stroke={color} /><Path d="M3.2 3.1 2.3 14l6.5 6.3c.6.6 1.5.6 2.1 0 .5-.5.5-1.3 0-1.9" stroke={color} /><Path d="m11.1 17 2.2 2.1c.6.6 1.5.6 2.1 0 .6-.6.5-1.4-.1-2" stroke={color} /><Path d="m14.2 14.2 2.8 2.6c.6.6 1.4.6 2 0 .6-.6.6-1.4 0-2l-4.1-3.9a2.9 2.9 0 0 0-4 0l-.9.9c-.6.6-1.4.6-2 0-.6-.6-.6-1.4 0-2l2.6-2.6c1.8-1.7 4.4-2.1 6.5-1l.6.3c.4.2.9.2 1.3.1l1.4-.3" stroke={color} /><Path d="m20.9 3 .9 11h-2" stroke={color} /></>,
  chat: color => <><Path d="M7 4.4h10a4.2 4.2 0 0 1 4.2 4.2v7.25a4.2 4.2 0 0 1-4.2 4.2h-6.9l-5.8 2.15v-4.0A4.2 4.2 0 0 1 2.8 15V8.6A4.2 4.2 0 0 1 7 4.4Z" stroke={color} /><Path d="M7.8 10.25h8.55M7.8 14.35h5.65" stroke={color} /></>,
};

export function TabGlyph({ kind, selected }: { kind: TabKind; selected: boolean }) {
  const color = selected ? sys.navigation.foreground : sys.navigation.muted;
  return <View testID="tab-glyph" accessible={false} accessibilityElementsHidden importantForAccessibility="no-hide-descendants" style={s.glyph}>
    <Svg width={25} height={25} viewBox="0 0 24 24" fill="none" strokeWidth={1.85} strokeLinecap="round" strokeLinejoin="round">
      {V30_ICON[kind](color)}
    </Svg>
  </View>;
}

/**
 * The name under the symbol uses a contrast-safe navigation pair. Never shrunk and never cut; the person's
 * text size decides, and `onTextLayout` hands the measured lines on so the bar's height can follow.
 */
export function TabLabel({ children, selected, onTextLayout }: { children: ReactNode; selected: boolean; onTextLayout?: TextProps['onTextLayout'] }) {
  const shown = useSelection(selected);
  return <View style={s.labelBox}>
    <T variant="navLabel" onTextLayout={onTextLayout}
      style={[s.label, { color: selected ? sys.navigation.foreground : sys.navigation.muted, fontWeight: selected ? '600' : '500' }]}>{children}</T>
    {/* V30: the selected tab carries a thin line under its name, so selection is not shown by colour alone. */}
    <Animated.View testID="tab-marker" pointerEvents="none" style={[s.marker, { opacity: shown }]} />
  </View>;
}

const s = StyleSheet.create({
  glyph: { width: 52, maxWidth: '100%', height: TAB_ICON, alignItems: 'center', justifyContent: 'center' },
  label: { textAlign: 'center', marginTop: TAB_LABEL_GAP },
  labelBox: { alignItems: 'center' },
  marker: { marginTop: 3, width: 18, height: 2.5, borderRadius: 9, backgroundColor: sys.navigation.foreground },
});
