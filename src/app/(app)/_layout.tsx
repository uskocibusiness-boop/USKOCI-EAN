import { Stack, useSegments } from 'expo-router';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { PorukaHost } from '../../ui/system/Poruka';
import { useSystemReducedMotion } from '../../hooks/useSystemReducedMotion';
import { useChangeSignal } from '../../hooks/useChangeSignal';
import { sys } from '../../ui/system/tokens';

/**
 * One account's app: the four root tabs (`(tabs)`) and every other screen pushed above them. A native stack gives each
 * pushed screen its own Back (the arrow, Android Back and the edge swipe) to exactly the screen it came from, and a finished
 * flow leaves by `router.replace`, which takes its own screen off the stack. Screens without a tab bar are simply pushed.
 */
const REDIRECT = { animation: 'none' as const };

export default function AppLayout() {
  const insets = useSafeAreaInsets();
  // One listener for the whole signed-in app: server events mark what changed, screens re-read only that.
  useChangeSignal();
  const reducedMotion = useSystemReducedMotion();
  const segments = useSegments() as string[];
  // The tabs draw their own outcome bar above the tab bar; a pushed screen has no tab bar, so its bar sits above the edge.
  const pushed = !segments.includes('(tabs)');
  return <>
    <Stack screenOptions={{ headerShown: false, animation: reducedMotion ? 'none' : 'slide_from_right',
      animationDuration: sys.motion.push, contentStyle: { backgroundColor: sys.color.ground } }}>
      <Stack.Screen name="(tabs)" />
      {/* Retired addresses that only redirect: they never move. */}
      <Stack.Screen name="mapa" options={REDIRECT} />
      <Stack.Screen name="prilike" options={REDIRECT} />
      <Stack.Screen name="moje-aktivnosti" options={REDIRECT} />
    </Stack>
    {pushed ? <PorukaHost clearance={Math.max(12, insets.bottom) + 12} /> : null}
  </>;
}
