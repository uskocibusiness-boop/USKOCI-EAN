import { useCallback, useEffect, useMemo, useState, type ReactNode } from 'react';
import { StyleSheet, View } from 'react-native';
import { useFocusEffect } from 'expo-router';
import { Glyph } from '../system/Glyph';
import { mediaClientService, type MediaPreview, type ProfilePhoto as ProfilePhotoRead } from '../../data/mediaClientService';
import type { Ishod } from '../../data/ports';
import { useOwnedEditor } from '../../hooks/useOwnedEditor';
import { useSesija } from '../../store/sesija';
import { AuthorizedPhoto } from './AuthorizedPhoto';
import { ownPhotoCache, type OwnPhotoScope } from './ownPhotoCache';
import { sys } from '../system/tokens';
import { T } from '../Text';
import { FactArt } from '../system/FactArt';
import { inicijali } from '../../lib/inicijali';
import { PhotoPages, PhotoViewer } from './PhotoViewer';
import { V2Action } from '../v2/V2Action';

/** The viewer is shared (both chats' photo tiles open it); it lives in its own file and is re-exported here. */
export { PhotoViewer, type PhotoReadContext } from './PhotoViewer';

/**
 * A confirmed empty list draws no gallery. Until that answer arrives, a compact
 * status distinguishes pending/failed reads from an actual task without photos.
 * Failed pages are still left out (owner's 8 Oct request: no large grey plate or
 * meaningless "1 / 1"); when none can be read, a compact explicit retry remains.
 * No image bytes, access decision or persistent cache are owned here. `owned`
 * is retained for caller compatibility.
 */
export function NeedPhotos({ needId }: { needId: string; owned?: boolean }) {
  const { user, accountRevision } = useSesija();
  const read = useCallback(() => mediaClientService.readNeedPhotos(needId), [needId]);
  const editor = useOwnedEditor(read);
  // A failed byte read belongs to this account's visit to this task. The same
  // asset may be published with another task, where it gets a fresh read.
  const lostScope = `${user?.id}:${accountRevision}:${needId}`;
  const [lost, setLost] = useState<{ scope: string; ids: ReadonlySet<string> }>(() => ({ scope: lostScope, ids: new Set() }));
  useFocusEffect(useCallback(() => { setLost(previous => previous.scope === lostScope && !previous.ids.size
    ? previous : { scope: lostScope, ids: new Set() }); }, [lostScope]));
  const lose = useCallback((assetId: string) => setLost(previous => {
    const ids = previous.scope === lostScope ? previous.ids : new Set<string>();
    return ids.has(assetId) ? previous : { scope: lostScope, ids: new Set(ids).add(assetId) };
  }), [lostScope]);
  const all = editor.data?.photos ?? [], currentLost = lost.scope === lostScope ? lost.ids : null;
  const photos = all.filter(photo => !currentLost?.has(photo.assetId));
  if (!photos.length) {
    const failed = !!editor.error || all.length > 0;
    if (!editor.loading && !failed) return null;
    return <View style={galleryStyles.status} testID="task-photo-status">
      <T variant="note" tone="muted" accessibilityLiveRegion="polite" accessibilityState={{ busy: editor.loading }}>
        {editor.loading ? 'Učitavanje fotografija…' : 'Fotografije trenutno nisu dostupne.'}
      </T>
      {!editor.loading && failed ? <V2Action compact kind="quiet" label="Pokušajte ponovo" onPress={() => {
        if (editor.error) void editor.refresh();
        else setLost({ scope: lostScope, ids: new Set<string>() });
      }} /> : null}
    </View>;
  }
  // The key is what the task has, not what could be read: a page that is left out does not make the others read their photos again.
  return <NeedPhotoGallery key={`${user?.id}:${accountRevision}:${needId}:${all.map(photo => photo.assetId).join(':')}`}
    needId={needId} photos={photos} onLost={lose} />;
}

/** A page whose photo cannot be read says so to the gallery once, and draws nothing. */
function Lost({ onLost }: { onLost: () => void }) {
  useEffect(() => { onLost(); }, [onLost]);
  return null;
}

function NeedPhotoGallery({ needId, photos, onLost }: { needId: string; photos: readonly MediaPreview[]; onLost: (assetId: string) => void }) {
  const [chosen, setIndex] = useState(0), [open, setOpen] = useState(false);
  // A page that was left out may have been the one the person stood on.
  const index = Math.min(chosen, photos.length - 1);
  useFocusEffect(useCallback(() => () => setOpen(false), []));
  const close = () => setOpen(false);
  const counter = `${index + 1} / ${photos.length}`;
  const context = { needId };
  return <>
    <View style={galleryStyles.inline} accessibilityElementsHidden={open} importantForAccessibility={open ? 'no-hide-descendants' : 'auto'}>
      <PhotoPages context={context} photos={photos} index={index} onIndex={setIndex} onOpen={page => { setIndex(page); setOpen(true); }}
        pending={<FactArt kind="photo" size={48} />} unavailable={assetId => <Lost onLost={() => onLost(assetId)} />}
        readAllForUnavailable />
      {/* The count of the pages is a fact about more than one photo; one photo is "1 / 1" and says nothing. */}
      {photos.length > 1 ? <View pointerEvents="none" style={galleryStyles.overlay}>
        <View style={galleryStyles.counter}><Glyph name="expand" size={16} />
          <T variant="meta" accessibilityLabel={`Fotografija ${index + 1} od ${photos.length}`}>{counter}</T></View>
      </View> : null}
    </View>
    {open ? <PhotoViewer context={context} photos={photos} index={index} onIndex={setIndex} onClose={close} /> : null}
  </>;
}

const galleryStyles = StyleSheet.create({
  status: { gap: 8, paddingVertical: 8 },
  inline: { borderRadius: sys.radius.cardCompact, overflow: 'hidden' },
  overlay: { position: 'absolute', bottom: 12, right: 12 },
  counter: { minHeight: 32, flexDirection: 'row', alignItems: 'center', gap: 8, paddingHorizontal: 12, paddingVertical: 6,
    borderRadius: sys.radius.pill, backgroundColor: sys.color.surface },
});

/**
 * The first step of reading the signed-in person's own face: which picture the profile has. A description that is recent enough is the answer and nothing is
 * asked; otherwise the profile is asked and the answer is remembered (an answer that says there is no photograph makes the cache forget what it kept of the profile).
 */
async function readOwnProfilePhoto(scope: OwnPhotoScope, profileId: string): Promise<Ishod<ProfilePhotoRead>> {
  const remembered = ownPhotoCache.description(scope, profileId);
  if (remembered?.fresh) return { ok: true, podatak: { profileId, photo: remembered.photo, authoritative: true } };
  const mark = ownPhotoCache.mark();
  const result = await mediaClientService.readProfilePhoto(profileId);
  if (result.ok) ownPhotoCache.rememberDescription(scope, profileId, result.podatak.photo, mark);
  return result;
}

/**
 * A person's face, or something standing in for it.
 *
 * Two call sites passed `fallback={null}` and the sheet above them tried to catch that with `??`,
 * which never fired because this component always returned an element. Anyone without a photo got
 * an empty green disc, and a photo that failed to load looked exactly like a person who had none.
 * The decision belongs here: a caller may pass its own fallback, but it cannot ask for nothing.
 *
 * `own` is for the signed-in person's own face only (owner's phone, 8 Oct 2026: it showed the photograph one moment and only the letter the next, because
 * every visit read it again and drew the letter meanwhile). Such a face is remembered in memory (`ownPhotoCache`): the description is not asked for again while
 * it is recent, and what is remembered is drawn at once, so there is no stand-in in between. Anyone else's face is read every time, as before.
 */
// Someone else's photo description (which picture belongs to the profile) is asked once and shared for a few minutes:
// a list that shows the same person five times sent five equal requests and drew initials, then the photo, on every
// visit (owner, 23.11.2026). Kept only in memory, per account revision; the image bytes stay in AuthorizedPhoto.
const OTHER_PHOTO_TTL_MS = 5 * 60_000;
const otherPhotoKnown = new Map<string, { at: number; read: ProfilePhotoRead }>();
const otherPhotoInFlight = new Map<string, Promise<Ishod<ProfilePhotoRead>>>();
function otherPhotoKey(accountId: string | undefined, accountRevision: number, profileId: string) {
  return `${accountId ?? ''}:${accountRevision}:${profileId}`;
}
function knownOtherPhoto(key: string): ProfilePhotoRead | undefined {
  const known = otherPhotoKnown.get(key);
  if (!known) return undefined;
  if (Date.now() - known.at > OTHER_PHOTO_TTL_MS) { otherPhotoKnown.delete(key); return undefined; }
  return known.read;
}
function readOtherPhoto(key: string, profileId: string): Promise<Ishod<ProfilePhotoRead>> {
  const known = knownOtherPhoto(key);
  if (known) return Promise.resolve({ ok: true, podatak: known });
  const pending = otherPhotoInFlight.get(key);
  if (pending) return pending;
  const request = mediaClientService.readProfilePhoto(profileId).then(result => {
    if (result.ok) {
      otherPhotoKnown.set(key, { at: Date.now(), read: result.podatak });
      if (otherPhotoKnown.size > 300) otherPhotoKnown.delete(otherPhotoKnown.keys().next().value!);
    }
    return result;
  }).finally(() => { otherPhotoInFlight.delete(key); });
  otherPhotoInFlight.set(key, request);
  return request;
}

export function ProfilePhoto({ profileId, fallback, size, initial, own = false }: { profileId: string; fallback?: ReactNode; size?: number; initial?: string | null;
  own?: boolean }) {
  const { user, accountRevision } = useSesija();
  const userId = user?.id;
  const scope = useMemo(() => own && userId ? { accountId: userId, accountRevision } : null, [own, userId, accountRevision]);
  const sharedKey = otherPhotoKey(user?.id, accountRevision, profileId);
  const read = useCallback(() => scope ? readOwnProfilePhoto(scope, profileId) : readOtherPhoto(sharedKey, profileId), [scope, profileId, sharedKey]);
  const editor = useOwnedEditor(read);
  const shared = scope ? undefined : knownOtherPhoto(sharedKey);
  // The remembered description is the one thing a screen may keep drawing while the profile is asked again. What an earlier read left in the editor is not
  // that: it may have been forgotten since (the photograph was changed or removed), so it counts only once the read that is under way has finished.
  const remembered = scope ? ownPhotoCache.description(scope, profileId) : undefined;
  const photo = scope ? remembered?.photo ?? (editor.loading ? null : editor.data?.photo ?? null) : editor.data?.photo ?? shared?.photo;
  const box = size ? { width: size, height: size, borderRadius: size / 2, aspectRatio: 1 }
    : { width: 112, height: 132, borderRadius: sys.radius.card, aspectRatio: 112 / 132 };
  // The one way to take letters from a name (lib/inicijali, critique A4): no name, no letters, and the person is drawn.
  const letter = inicijali(initial);
  // What stands for the person when there is no photograph, or when it cannot be read right now.
  const standIn = fallback ? <>{fallback}</> : <View accessibilityLabel={letter ? `Bez fotografije: ${letter}` : 'Bez fotografije'}
    style={[box, { backgroundColor: sys.color.greenSoft, alignItems: 'center', justifyContent: 'center' }]}>
    {letter ? <T accessible={false} variant="title" style={{ color: sys.color.green }}>{letter}</T>
      : <FactArt kind="person" size={size ? Math.round(size / 2.2) : 40} />}
  </View>;
  if (photo) return <AuthorizedPhoto assetId={photo.assetId} profileId={profileId} label="Profilna fotografija" own={own}
    contentFit={size ? 'cover' : 'contain'} style={box} pending={standIn} unavailable={size ? standIn : undefined} />;
  if (editor.loading && !shared) return <View accessible accessibilityLabel="Učitavanje fotografije" accessibilityState={{ busy: true }}
    style={[box, { alignItems: 'center', justifyContent: 'center', overflow: 'hidden' }]}>
    <View accessibilityElementsHidden importantForAccessibility="no-hide-descendants">{standIn}</View>
  </View>;
  return standIn;
}
