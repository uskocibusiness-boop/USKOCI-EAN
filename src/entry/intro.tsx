import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { AppState, Platform, Pressable, StyleSheet, Text, View, type ViewInstance } from 'react-native';
import * as Linking from 'expo-linking';
import * as Notifications from 'expo-notifications';
import { Asset } from 'expo-asset';
import Animated, { cancelAnimation, Easing, useAnimatedStyle, useDerivedValue, useSharedValue, withTiming } from 'react-native-reanimated';
import { scheduleOnRN } from 'react-native-worklets';
import { useT } from '@/i18n'
import { releaseEntrySplash } from './splash';
import { Artwork, INTRO_ASSETS } from './artwork';
import { INTRO_COVER_END, introCoverOpacity, type IntroName, type IntroRect } from './timeline';
import { introAccountInterrupted, introDestination, introOrdinaryLaunch } from './launch-policy';

const WelcomeLogoContext = createContext<(rect: IntroRect | null) => void>(() => {});
const EntryReadyContext = createContext(false);
export const useLogoTarget = () => useContext(WelcomeLogoContext);
export const useIntroReady = () => useContext(EntryReadyContext);
// One cosmetic intro per JS cold start, not per account or foreground event.
let consumed = false;
const PROBE_LIMIT = 1200;
const PLAYBACK_LIMIT = INTRO_COVER_END + 900;

/** Launch origin, local art and native splash release, outside the component so it stays compiled. */
async function prepareIntro(live: () => boolean, decoded: () => Promise<void>): Promise<boolean> {
  const [url, response] = await Promise.all([Linking.getInitialURL(), Notifications.getLastNotificationResponseAsync()]);
  if (!live() || !introOrdinaryLaunch(url, response !== null)) return false;
  await Promise.all([Asset.loadAsync(INTRO_ASSETS), decoded()]);
  if (!live()) return false;
  await releaseEntrySplash();
  return true;
}

type Props = { children: ReactNode; skip: boolean; account: string | null; loaded: boolean };
export function Intro({ children, skip, account, loaded }: Props) {
  const t = useT();
  const [playbackStage, setStage] = useState<'probe' | 'play' | 'done'>(() => consumed || skip || Platform.OS === 'web' ? 'done' : 'probe');
  // A changed launch condition is an input, not a second playback state transition.
  const stage = playbackStage === 'done' || consumed || skip
    || (AppState.currentState !== null && AppState.currentState !== 'active') ? 'done' : playbackStage;
  const [size, setSize] = useState({ width: 0, height: 0 });
  const [origin, setOrigin] = useState({ x: 0, y: 0 });
  const [welcome, setWelcome] = useState<IntroRect | null>(null);
  // Asset.loadAsync resolves the bundled files. Native Image.onLoad observes
  // their decode. Missing callbacks from invisible views must never block entry.
  const images = useRef(new Set<IntroName>());
  const waiting = useRef<(() => void) | undefined>(undefined);
  const decoded = useCallback((name: IntroName) => {
    images.current.add(name);
    if (images.current.size === INTRO_ASSETS.length) waiting.current?.();
  }, []);
  // The clock lives on the UI thread; React renders the intro once and never per frame.
  const time = useSharedValue(0);
  const root = useRef<ViewInstance>(null);
  const retired = useRef(stage === 'done');
  const firstAccount = useRef<{ value: string | null } | null>(null);
  const finish = useCallback(() => { retired.current = true; consumed = true; setStage('done'); }, []);
  const publishLogo = useCallback((rect: IntroRect | null) => {
    if (!retired.current) setWelcome(previous => previous?.left === rect?.left && previous?.top === rect?.top
      && previous?.width === rect?.width ? previous : rect);
  }, []);
  useEffect(() => { if (stage === 'done') { retired.current = true; consumed = true; void releaseEntrySplash().catch(() => {}); } }, [stage]);
  useEffect(() => {
    if (retired.current) return;
    if (introAccountInterrupted(firstAccount.current, loaded, account)) { finish(); return; }
    if (loaded && !firstAccount.current) firstAccount.current = { value: account };
  }, [account, loaded, finish]);
  const done = stage === 'done';
  useEffect(() => {
    if (done) return;
    const sub = AppState.addEventListener('change', state => { if (state !== 'active') finish(); });
    // Incoming native intents can arrive after the initial launch probe, while
    // the protected router is still restoring or remains on the same path.
    // Observe only; Auth and notification handlers still own validation and navigation.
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
    const waitForImages = () => new Promise<void>(resolve => {
      if (images.current.size === INTRO_ASSETS.length) return resolve();
      const timer = setTimeout(release, 260);
      function release() { clearTimeout(timer); waiting.current = undefined; resolve(); }
      waiting.current = release;
    });
    prepareIntro(live, waitForImages).then(ready => { if (live()) { if (ready) setStage('play'); else finish(); } },
      () => { if (live()) finish(); });
    return () => { active = false; waiting.current?.(); };
  }, [stage, skip, hasLayout, finish]);
  useEffect(() => {
    if (stage !== 'play' || skip || retired.current) return;
    let active = true, frame = 0;
    const timeout = setTimeout(finish, PLAYBACK_LIMIT);
    const start = () => {
      if (!active || retired.current) return;
      time.set(withTiming(INTRO_COVER_END, { duration: INTRO_COVER_END, easing: Easing.linear }, completed => {
        if (completed) scheduleOnRN(finish);
      }));
    };
    // Give native splash removal two frame opportunities before the clock begins.
    frame = requestAnimationFrame(() => { if (active && !retired.current) frame = requestAnimationFrame(start); });
    return () => { active = false; cancelAnimationFrame(frame); clearTimeout(timeout); cancelAnimation(time); };
  }, [stage, skip, finish, time]);
  const opacity = useDerivedValue(() => introCoverOpacity(time.get()));
  const fade = useAnimatedStyle(() => ({ opacity: opacity.get() }));
  const covered = stage !== 'done' && !skip;
  const end = useMemo(() => introDestination(size.width, size.height, origin, welcome), [size, origin, welcome]);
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
        accessibilityElementsHidden={covered} importantForAccessibility={covered ? 'no-hide-descendants' : 'auto'}>
        <EntryReadyContext.Provider value={done && hasLayout && loaded}>{children}</EntryReadyContext.Provider>
      </View>
      {covered ? <Animated.View testID="brand-intro" accessibilityViewIsModal style={[styles.cover, fade]}>
        {/* Mounted while probing (every layer is transparent at t=0) so the local art is decoded before the clock starts. */}
        {hasLayout ? <Artwork time={time} width={size.width} height={size.height} end={end} decoded={decoded} /> : null}
        <Pressable accessibilityRole="button" accessibilityLabel={t('Preskočite uvod')} onPress={finish} style={styles.skip}>
          <Text style={styles.skipText}>{t('Preskočite')}</Text>
        </Pressable>
      </Animated.View> : null}
    </View>
  </WelcomeLogoContext.Provider>;
}
const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: '#fff' }, content: { flex: 1 },
  cover: { position: 'absolute', top: 0, right: 0, bottom: 0, left: 0, backgroundColor: '#fff', zIndex: 100 },
  skip: { position: 'absolute', bottom: '12%', alignSelf: 'center', minHeight: 48, minWidth: 96, alignItems: 'center', justifyContent: 'center' },
  skipText: { fontFamily: 'UskociSans-SemiBold', color: '#47534c', fontSize: 14 },
});
