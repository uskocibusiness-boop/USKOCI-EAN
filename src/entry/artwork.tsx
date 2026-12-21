import { Image, StyleSheet, View } from 'react-native';
import Animated, { useAnimatedProps, useAnimatedStyle, useDerivedValue, useSharedValue, type SharedValue } from 'react-native-reanimated';
import { scheduleOnUI } from 'react-native-worklets';
import Svg, { Defs, Image as SvgImage, Mask, Path } from 'react-native-svg';
import { memo, useEffect, useId } from 'react';
import {
  INTRO_ATLAS, INTRO_JOINED_ARC, INTRO_JOINED_LENGTH, INTRO_JOINED_PATHS, INTRO_ORDER, INTRO_PIVOT,
  aimIntro, artworkTime, introArrival, introArtwork, introJoinedDash, introMarkScale, placementTime, winkScale,
  type IntroArrival, type IntroArtwork, type IntroName, type IntroRect,
} from './timeline';
const art: Record<IntroName, number> = {
  joined: require('../../assets/brand/intro/joined.webp'),
  o: require('../../assets/brand/intro/o.webp'), ci: require('../../assets/brand/intro/ci.webp'),
  k: require('../../assets/brand/intro/k.webp'), s: require('../../assets/brand/intro/s.webp'),
  i: require('../../assets/brand/intro/i.webp'), 'green-head': require('../../assets/brand/intro/green-head.webp'),
  'orange-head': require('../../assets/brand/intro/orange-head.webp'), pin: require('../../assets/brand/intro/pin.webp'),
  smile: require('../../assets/brand/intro/smile.webp'), full: require('../../assets/brand/intro/full.webp'),
};
export const INTRO_ASSETS: number[] = Object.values(art);
const AnimatedPath = Animated.createAnimatedComponent(Path);
type Frame = SharedValue<IntroArtwork>;

/**
 * Drawing only; the caller owns the clock, skip, interruptions and navigation.
 * The layer tree is rendered once. Each frame is evaluated on the UI thread and applied as
 * transform/opacity (plus one small stroke mask while `joined` is revealed), so JS work and
 * React rendering never sit on the frame path.
 */
type ArtworkProps = {
  time: SharedValue<number>; width: number; height: number; end: IntroRect; decoded:(name:IntroName)=>void
};
export const Artwork = memo(function Artwork({ time, width, height, end, decoded }: ArtworkProps) {
  const motion = useDerivedValue(() => artworkTime(time.get()));
  const placement = useDerivedValue(() => placementTime(time.get()));
  const wink = useDerivedValue(() => winkScale(time.get()));
  const frame = useDerivedValue(() => introArtwork(motion.get(), width));
  const base = introMarkScale(width);
  const arrival = useSharedValue<IntroArrival>({end});
  useEffect(() => {
    scheduleOnUI(() => {
      'worklet';
      const current = arrival.get();
      const next = aimIntro(time.get(), width, height, current, end);
      if (next !== current) arrival.set(next);
    });
  }, [arrival, end, height, time, width]);
  const group = useAnimatedStyle(() => {
    const f = introArrival(placement.get(), width, height, arrival.get());
    return { opacity: f.opacity, transform: [{ translateX: f.x }, { translateY: f.y }, { scale: f.scale / base }] };
  });
  if (width <= 0 || height <= 0 || end.width <= 0) return null;
  return <Animated.View pointerEvents="none" style={[styles.group, { width: 2322 * base, height: 724 * base }, group]}>
    {INTRO_ORDER.map(name => <Layer key={name} name={name} frame={frame} base={base} decoded={decoded}
      wink={name === 'green-head' ? wink : undefined} />)}
  </Animated.View>;
});

const Layer = memo(function Layer({ name, frame, base, wink, decoded }: {
  name: IntroName; frame: Frame; base: number; wink?: SharedValue<number>; decoded: ArtworkProps['decoded']
}) {
  const [x, y, w, h] = INTRO_ATLAS[name];
  const [cx, cy] = INTRO_PIVOT[name] ?? [x, y];
  const style = useAnimatedStyle(() => {
    const l = frame.get().layers[name];
    return { opacity: l.opacity, transform: [{ translateX: l.tx * base }, { translateY: l.ty * base }, { scaleX: l.sx }, { scaleY: wink ? wink.get() : l.sy }] };
  });
  const box = { left: x * base, top: y * base, width: w * base, height: h * base, transformOrigin: [(cx - x) * base, (cy - y) * base, 0] };
  const image = <Image source={art[name]} fadeDuration={0} style={styles.fill} resizeMode="stretch"
    onLoad={() => decoded(name)} />;
  return <Animated.View style={[styles.layer, box, style]}>
    {name === 'joined' ? <JoinedReveal frame={frame} width={w * base} height={h * base}>{image}</JoinedReveal>
      : name === 'smile' ? <SmileReveal frame={frame} width={w * base}>{image}</SmileReveal> : image}
  </Animated.View>;
});

/** Original center-out rectangle reveal of the smile. */
function SmileReveal({ frame, width, children }: { frame: Frame; width: number; children: React.ReactNode }) {
  const progress = useDerivedValue(() => frame.get().smile);
  const clip = useAnimatedStyle(() => { const p = progress.get(); return { left: width * (1 - p) / 2, width: width * p }; });
  const inner = useAnimatedStyle(() => ({ left: -width * (1 - progress.get()) / 2 }));
  return <Animated.View style={[styles.clip, clip]}><Animated.View style={[styles.layer, { top: 0, bottom: 0, width }, inner]}>{children}</Animated.View></Animated.View>;
}

/** Stroke-mask reveal of the joined body while it grows; the plain image once complete. */
function JoinedReveal({ frame, width, height, children }: { frame: Frame; width: number; height: number; children: React.ReactNode }) {
  const id = `intro-joined-${useId().replace(/[^a-zA-Z0-9-]/g, '')}`;
  const [x, y, w, h] = INTRO_ATLAS.joined;
  const progress = useDerivedValue(() => frame.get().joined);
  const masked = useAnimatedStyle(() => { const p = progress.get(); return { opacity: p > 0 && p < 1 ? 1 : 0 }; });
  const plain = useAnimatedStyle(() => ({ opacity: progress.get() >= 1 ? 1 : 0 }));
  const stroke = useAnimatedProps(() => {
    const p = progress.get();
    return { strokeDashoffset: INTRO_JOINED_LENGTH - introJoinedDash(p, INTRO_JOINED_ARC), strokeWidth: 232 * Math.min(1, p * 12) };
  });
  return <View style={styles.fill}>
    <Animated.View style={[styles.fill, plain]}>{children}</Animated.View>
    <Animated.View style={[StyleSheet.absoluteFill, masked]}>
      <Svg width={width} height={height} viewBox={`${x} ${y} ${w} ${h}`}>
        <Defs>
          <Mask id={id} maskUnits="userSpaceOnUse" x={x} y={y} width={w} height={h}>
            {INTRO_JOINED_PATHS.map(d => <AnimatedPath key={d} d={d} stroke="#fff" fill="none" strokeLinecap="round"
              strokeDasharray={[INTRO_JOINED_LENGTH, INTRO_JOINED_LENGTH]} animatedProps={stroke} />)}
          </Mask>
        </Defs>
        <SvgImage href={art.joined} x={x} y={y} width={w} height={h} preserveAspectRatio="none" mask={`url(#${id})`} />
      </Svg>
    </Animated.View>
  </View>;
}

const styles = StyleSheet.create({
  group: { position: 'absolute', left: 0, top: 0, transformOrigin: [0, 0, 0] },
  layer: { position: 'absolute' },
  clip: { position: 'absolute', top: 0, bottom: 0, overflow: 'hidden' },
  fill: { width: '100%', height: '100%' },
});
