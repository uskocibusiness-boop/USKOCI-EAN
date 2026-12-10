import { Image, StyleSheet, View } from 'react-native';
import Animated, { useAnimatedProps, useAnimatedStyle, useDerivedValue, type SharedValue } from 'react-native-reanimated';
import Svg, { Defs, Image as SvgImage, Mask, Path } from 'react-native-svg';
import { useId } from 'react';
import {
  R46_ATLAS, R46_JOINED_ARC, R46_JOINED_LENGTH, R46_JOINED_PATHS, R46_ORDER, R46_PIVOT,
  r46Frame, r46JoinedDash, r46MarkScale, type R46FrameModel, type R46Name, type R46Rect,
} from './r46IntroTimeline';
const art: Record<R46Name, number> = {
  joined: require('../../../assets/brand/r46/intro/joined.webp'),
  o: require('../../../assets/brand/r46/intro/o.webp'), ci: require('../../../assets/brand/r46/intro/ci.webp'),
  k: require('../../../assets/brand/r46/intro/k.webp'), s: require('../../../assets/brand/r46/intro/s.webp'),
  i: require('../../../assets/brand/r46/intro/i.webp'), 'green-head': require('../../../assets/brand/r46/intro/green-head.webp'),
  'orange-head': require('../../../assets/brand/r46/intro/orange-head.webp'), pin: require('../../../assets/brand/r46/intro/pin.webp'),
  smile: require('../../../assets/brand/r46/intro/smile.webp'), full: require('../../../assets/brand/r46/intro/full.webp'),
};
export const R46_INTRO_ASSETS: number[] = Object.values(art);
const AnimatedPath = Animated.createAnimatedComponent(Path);
type Frame = SharedValue<R46FrameModel>;

/**
 * Drawing only; the caller owns the clock, skip, interruptions and navigation.
 * The layer tree is rendered once. Each frame is evaluated on the UI thread and applied as
 * transform/opacity (plus one small stroke mask while `joined` is revealed), so JS work and
 * React rendering never sit on the frame path.
 */
export function R46IntroArtwork({ time, width, height, end }: { time: SharedValue<number>; width: number; height: number; end: R46Rect }) {
  const frame = useDerivedValue(() => r46Frame(time.get(), width, height, end));
  const base = r46MarkScale(width);
  const group = useAnimatedStyle(() => {
    const f = frame.get();
    return { transform: [{ translateX: f.x }, { translateY: f.y }, { scale: f.scale / base }] };
  });
  if (width <= 0 || height <= 0 || end.width <= 0) return null;
  return <Animated.View pointerEvents="none" style={[styles.group, { width: 2322 * base, height: 724 * base }, group]}>
    {R46_ORDER.map(name => <Layer key={name} name={name} frame={frame} base={base} />)}
  </Animated.View>;
}

function Layer({ name, frame, base }: { name: R46Name; frame: Frame; base: number }) {
  const [x, y, w, h] = R46_ATLAS[name];
  const [cx, cy] = R46_PIVOT[name] ?? [x, y];
  const style = useAnimatedStyle(() => {
    const l = frame.get().layers[name];
    return { opacity: l.opacity, transform: [{ translateX: l.tx * base }, { translateY: l.ty * base }, { scaleX: l.sx }, { scaleY: l.sy }] };
  });
  const box = { left: x * base, top: y * base, width: w * base, height: h * base, transformOrigin: [(cx - x) * base, (cy - y) * base, 0] };
  const image = <Image source={art[name]} fadeDuration={0} style={styles.fill} resizeMode="stretch" />;
  return <Animated.View style={[styles.layer, box, style]}>
    {name === 'joined' ? <JoinedReveal frame={frame} width={w * base} height={h * base}>{image}</JoinedReveal>
      : name === 'smile' ? <SmileReveal frame={frame} width={w * base}>{image}</SmileReveal> : image}
  </Animated.View>;
}

/** Original center-out rectangle reveal of the smile. */
function SmileReveal({ frame, width, children }: { frame: Frame; width: number; children: React.ReactNode }) {
  const clip = useAnimatedStyle(() => { const p = frame.get().smile; return { left: width * (1 - p) / 2, width: width * p }; });
  const inner = useAnimatedStyle(() => ({ left: -width * (1 - frame.get().smile) / 2 }));
  return <Animated.View style={[styles.clip, clip]}><Animated.View style={[styles.layer, { top: 0, bottom: 0, width }, inner]}>{children}</Animated.View></Animated.View>;
}

/** Stroke-mask reveal of the joined body while it grows; the plain image once complete. */
function JoinedReveal({ frame, width, height, children }: { frame: Frame; width: number; height: number; children: React.ReactNode }) {
  const id = `r46-joined-${useId().replace(/[^a-zA-Z0-9-]/g, '')}`;
  const [x, y, w, h] = R46_ATLAS.joined;
  const masked = useAnimatedStyle(() => { const p = frame.get().joined; return { opacity: p > 0 && p < 1 ? 1 : 0 }; });
  const plain = useAnimatedStyle(() => ({ opacity: frame.get().joined >= 1 ? 1 : 0 }));
  const stroke = useAnimatedProps(() => {
    const p = frame.get().joined;
    return { strokeDashoffset: R46_JOINED_LENGTH - r46JoinedDash(p, R46_JOINED_ARC), strokeWidth: 232 * Math.min(1, p * 12) };
  });
  return <View style={styles.fill}>
    <Animated.View style={[styles.fill, plain]}>{children}</Animated.View>
    <Animated.View style={[StyleSheet.absoluteFill, masked]}>
      <Svg width={width} height={height} viewBox={`${x} ${y} ${w} ${h}`}>
        <Defs>
          <Mask id={id} maskUnits="userSpaceOnUse" x={x} y={y} width={w} height={h}>
            {R46_JOINED_PATHS.map(d => <AnimatedPath key={d} d={d} stroke="#fff" fill="none" strokeLinecap="round"
              strokeDasharray={[R46_JOINED_LENGTH, R46_JOINED_LENGTH]} animatedProps={stroke} />)}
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
