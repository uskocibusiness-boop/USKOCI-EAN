import { createContext, useCallback, useContext, useEffect, useRef, useState, type ReactNode } from 'react';
import { AppState, Platform, Pressable, StyleSheet, Text, View, type ViewInstance } from 'react-native';
import * as Linking from 'expo-linking';
import * as Notifications from 'expo-notifications';
import { Asset } from 'expo-asset';
import Animated, { cancelAnimation, Easing, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import { scheduleOnRN } from 'react-native-worklets';
import { releaseEntrySplash } from '../../bootstrap/entrySplashBootstrap';
import { R46IntroArtwork, R46_INTRO_ASSETS } from './R46IntroArtwork';
import { R46_DURATION, type R46Rect } from './r46IntroTimeline';
import { r46AccountInterrupted, r46Destination, r46OrdinaryLaunch } from './r46StartupPolicy';

const WelcomeLogoContext = createContext<(rect: R46Rect | null) => void>(() => {});
export const useR46WelcomeLogo = () => useContext(WelcomeLogoContext);
// One cosmetic intro per JS cold start, not per account or foreground event.
let consumed = false;
const PROBE_LIMIT = 1200;
const PLAYBACK_LIMIT = R46_DURATION + 900;

/** Launch origin, local art and native splash release, outside the component so it stays compiled. */
async function prepareIntro(live: () => boolean): Promise<boolean> {
  const [url, response] = await Promise.all([Linking.getInitialURL(), Notifications.getLastNotificationResponseAsync()]);
  if (!live() || !r46OrdinaryLaunch(url, response !== null)) return false;
  await Asset.loadAsync(R46_INTRO_ASSETS);
  if (!live()) return false;
  await releaseEntrySplash();
  return true;
}

type Props = { children: ReactNode; skip: boolean; account: string | null; loaded: boolean };
export function R46StartupHost({ children, skip, account, loaded }: Props) {
  const [playbackStage, setStage] = useState<'probe' | 'play' | 'done'>(() => consumed || skip || Platform.OS === 'web' ? 'done' : 'probe');
  // A changed launch condition is an input, not a second playback state transition.
  const stage = playbackStage === 'done' || consumed || skip
    || (AppState.currentState !== null && AppState.currentState !== 'active') ? 'done' : playbackStage;
  const [size, setSize] = useState({ width: 0, height: 0 });
  const [origin, setOrigin] = useState({ x: 0, y: 0 });
  const [welcome, setWelcome] = useState<R46Rect | null>(null);
  // The clock lives on the UI thread; React renders the intro once and never per frame.
  const time = useSharedValue(0);
  const root = useRef<ViewInstance>(null);
  const retired = useRef(stage === 'done');
  const firstAccount = useRef<{ value: string | null } | null>(null);
  const finish = useCallback(() => { retired.current = true; consumed = true; setStage('done'); }, []);
  const publishLogo = useCallback((rect: R46Rect | null) => { if (!retired.current) setWelcome(rect); }, []);
  useEffect(() => { if (stage === 'done') { retired.current = true; consumed = true; } }, [stage]);
  useEffect(() => {
    if (retired.current) return;
    if (r46AccountInterrupted(firstAccount.current, loaded, account)) { finish(); return; }
    if (loaded && !firstAccount.current) firstAccount.current = { value: account };
  }, [account, loaded, finish]);
  const done = stage === 'done';
  useEffect(() => {
    if (done) return;
    const sub = AppState.addEventListener('change', state => { if (state !== 'active') finish(); });
    // Incoming native intents can arrive after the initial launch probe, while
    // the protected router is still restoring or remains on the same path.
    // Observe only; Auth and PushRuntime still own validation and navigation.
    const link = Linking.addEventListener('url', finish);
    const notification = Notifications.addNotificationResponseReceivedListener(finish);
    return () => { sub.remove(); link.remove(); notification.remove(); };
  }, [done, finish]);
  const hasLayout = size.width > 0 && size.height > 0;
  useEffect(() => {
    if (stage !== 'probe') return;
    // Bound the entire probe, including native layout and a stalled native read.
    const timeout = setTimeout(finish, PROBE_LIMIT);
    return () => clearTimeout(timeout);
  }, [stage, finish]);
  useEffect(() => {
    if (stage !== 'probe' || skip || !hasLayout) return;
    let active = true;
    const live = () => active && !retired.current;
    prepareIntro(live).then(ready => { if (live()) { if (ready) setStage('play'); else finish(); } },
      () => { if (live()) finish(); });
    return () => { active = false; };
  }, [stage, skip, hasLayout, finish]);
  useEffect(() => {
    if (stage !== 'play' || skip || retired.current) return;
    let active = true, frame = 0;
    const timeout = setTimeout(finish, PLAYBACK_LIMIT);
    const start = () => {
      if (!active || retired.current) return;
      time.set(withTiming(R46_DURATION, { duration: R46_DURATION, easing: Easing.linear }, completed => {
        if (completed) scheduleOnRN(finish);
      }));
    };
    // Give native splash removal two frame opportunities before the clock begins.
    frame = requestAnimationFrame(() => { if (active && !retired.current) frame = requestAnimationFrame(start); });
    return () => { active = false; cancelAnimationFrame(frame); clearTimeout(timeout); cancelAnimation(time); };
  }, [stage, skip, finish, time]);
  const fade = useAnimatedStyle(() => { const t = time.get(); return { opacity: t > 3900 ? Math.max(0, (R46_DURATION - t) / 130) : 1 }; });
  const covered = stage !== 'done' && !skip;
  const end = r46Destination(size.width, size.height, origin, welcome);
  return <WelcomeLogoContext.Provider value={publishLogo}>
    <View ref={root} collapsable={false} style={styles.root} onLayout={event => {
      const { width, height } = event.nativeEvent.layout;
      setSize(previous => previous.width === width && previous.height === height ? previous : { width, height });
      const view = root.current;
      view?.measureInWindow((x, y) => {
        if (root.current === view && !retired.current) setOrigin(previous => previous.x === x && previous.y === y ? previous : { x, y });
      });
    }}>
      <View style={styles.content} pointerEvents={covered ? 'none' : 'auto'}
        accessibilityElementsHidden={covered} importantForAccessibility={covered ? 'no-hide-descendants' : 'auto'}>{children}</View>
      {covered ? <Animated.View testID="r46-startup-intro" accessibilityViewIsModal style={[styles.cover, fade]}>
        {/* Mounted while probing (every layer is transparent at t=0) so the local art is decoded before the clock starts. */}
        {hasLayout ? <R46IntroArtwork time={time} width={size.width} height={size.height} end={end} /> : null}
        <Pressable accessibilityRole="button" accessibilityLabel="Preskočite uvod" onPress={finish} style={styles.skip}>
          <Text style={styles.skipText}>Preskočite</Text>
        </Pressable>
      </Animated.View> : null}
    </View>
  </WelcomeLogoContext.Provider>;
}
const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: '#fff' }, content: { flex: 1 },
  cover: { position: 'absolute', top: 0, right: 0, bottom: 0, left: 0, backgroundColor: '#fff', zIndex: 100 },
  skip: { position: 'absolute', bottom: '12%', alignSelf: 'center', minHeight: 48, minWidth: 96, alignItems: 'center', justifyContent: 'center' },
  skipText: { color: '#47534c', fontSize: 14 },
});
