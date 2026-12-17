import { useState, type ReactNode } from 'react';
import { ActivityIndicator, StyleSheet, View } from 'react-native';
import { T } from '../Text';
import { FactArt } from '../system/FactArt';
import { Surface } from '../system/Surface';
import { Disclosure } from '../system/Disclosure';
import { Image } from 'expo-image';
import { sys } from '../system/tokens';
import { useLayoutClass } from '../system/textScale';
import { TASK_PHOTO_NOTICE } from '../media/photoWords';

/**
 * The parts of the task photo screen (/fotografije-zadatka), drawings only: the route's controller owns the journal, the
 * upload identity, the retry, the cancel and the removal; the design gallery (/dizajn-objava) draws the same parts from
 * fixtures. Since 2026-10-07 a tile is the shared photo tile both chats draw (`ui/media/PhotoAttachTiles`), so the screen
 * and the conversations show one photo one way.
 */

export type PhotoTone = 'progress' | 'success' | 'error' | 'info';

/** The side of a tile that stands alone in its row (large text). */
const STACKED_TILE = 240;

/** What just happened, in one line whose look says what kind of news it is. Announced politely; an error as an alert. */
export function PhotoStatus({ text, tone }: { text: string; tone: PhotoTone }) {
  return <View style={s.status} accessibilityLiveRegion="polite">
    {tone === 'progress' ? <ActivityIndicator size="small" color={sys.color.green} />
      : tone === 'success' ? <FactArt kind="check" size={18} /> : null}
    <T variant="body" accessibilityRole={tone === 'error' ? 'alert' : undefined} style={[s.grow, { color: tone === 'success'
      ? sys.color.green : tone === 'error' ? sys.color.danger : sys.color.ink }]}>{text}</T>
  </View>;
}

/** Two square tiles to a row, filling the width exactly (a percentage width wrapped at 320 dp). */
export function PhotoGrid({ children }: { children: (tile: number) => ReactNode }) {
  const [width, setWidth] = useState(0);
  // At large text (or on a very narrow screen) a tile's words need more than half the width: one tile to a row, and no taller than a
  // thumbnail can usefully be (a square as wide as a phone is a whole screen for one photo). The layout class is the one rule for that, so a
  // gallery can show it too.
  const { stacked } = useLayoutClass();
  const tile = !width ? 0 : stacked ? Math.min(width, STACKED_TILE) : Math.floor((width - sys.space.sm) / 2);
  return <View style={s.grid} onLayout={event => setWidth(event.nativeEvent.layout.width)}>{tile ? children(tile) : null}</View>;
}

/** While the first read runs: two quiet squares where the photos will stand, and one sentence. */
export function PhotosLoading() {
  return <View style={s.loading} accessibilityLiveRegion="polite">
    <PhotoGrid>{tile => <>
      <View style={[{ width: tile, height: tile }, s.placeholder]} />
      <View style={[{ width: tile, height: tile }, s.placeholder]} />
    </>}</PhotoGrid>
    <T variant="meta" tone="muted">Učitavamo fotografije…</T>
  </View>;
}

/**
 * V30 (17.12.2026): the limits in one line, and how photos are kept and processed behind one quiet disclosure. The
 * processing notice is still shown word for word in the picker before any photo is chosen (`PhotoAttachSheet`).
 */
export function PhotosPrivacyNote({ limits }: { limits: string }) {
  // The first sentence is the limit; the rest (metadata, who sees the draft) belongs with how photos are kept.
  const cut = limits.indexOf('. ');
  const head = cut > 0 ? limits.slice(0, cut + 1) : limits, rest = cut > 0 ? limits.slice(cut + 2) : '';
  return <Surface kind="note" style={s.privacy}>
    <T variant="note" tone="muted">{head}</T>
    <Disclosure label="Kako se fotografije čuvaju i obrađuju" divider>
      {rest ? <T variant="note" tone="muted">{rest}</T> : null}
      <T variant="note" tone="muted">{TASK_PHOTO_NOTICE}</T>
    </Disclosure>
  </Surface>;
}

/** V30: the empty page of task photos, with the app's own 3D camera and why photos help. */
export function PhotosEmpty() {
  return <View style={s.empty}>
    <Image source={CAMERA} style={s.emptyArt} contentFit="contain" accessible={false} />
    <T variant="title" style={s.center} accessibilityRole="header">Dodajte fotografije zadatka</T>
    <T variant="copy" tone="muted" style={s.center}>Jedna do tri jasne fotografije pomažu ljudima da razumeju zadatak.</T>
  </View>;
}
const CAMERA = require('../../../assets/illustrations/natural-v1/camera.webp');

const s = StyleSheet.create({
  grow: { flex: 1 },
  status: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm, minHeight: 24 },
  grid: { flexDirection: 'row', flexWrap: 'wrap', gap: sys.space.sm },
  placeholder: { backgroundColor: sys.color.wash, borderRadius: sys.radius.control },
  loading: { gap: sys.space.md },
  privacy: { gap: sys.space.xs },
  empty: { alignItems: 'center', gap: sys.space.sm, paddingTop: sys.space.xl, paddingBottom: sys.space.lg, paddingHorizontal: sys.space.lg },
  emptyArt: { width: 96, height: 96, marginBottom: sys.space.sm },
  center: { textAlign: 'center' },
});
