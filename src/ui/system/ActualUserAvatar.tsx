import { useCallback, useEffect } from 'react';
import { StyleSheet, View } from 'react-native';
import { ownProfileClientService, type OwnProfileIdentity } from '../../data/ownProfileClientService';
import { useFocusedResource } from '../../hooks/useFocusedResource';
import { inicijali } from '../../lib/inicijali';
import { sesijaSada, useSesija } from '../../store/sesija';
import { ProfilePhoto } from '../media/ContextPhotos';
import { ownPhotoCache } from '../media/ownPhotoCache';
import { Press } from '../Press';
import { Avatar } from './Avatar';
import { sys } from './tokens';

export const ROOT_AVATAR_SIZE = 48;
const TARGET = 56;
let lastIdentity: { scope: string; identity: unknown; at: number } | null = null;
/** The header's name and face are not read again within this time (17.12.2026: every tab read them again). */
const IDENTITY_FRESH_MS = 60_000;
/** Records a face read for `scope` (when there is one) and answers the face kept for it. Module state, not render state. */
function rememberIdentity(scope: string, read: unknown): unknown {
  if (read && (lastIdentity?.scope !== scope || lastIdentity.identity !== read)) lastIdentity = { scope, identity: read, at: Date.now() };
  return lastIdentity?.scope === scope ? lastIdentity.identity : null;
}
function forgetIdentity() { lastIdentity = null; }
/** The identity read for `scope` less than `IDENTITY_FRESH_MS` ago, or null. */
function freshIdentity(scope: string): unknown {
  const fresh = lastIdentity;
  return fresh && fresh.scope === scope && Date.now() - fresh.at < IDENTITY_FRESH_MS ? fresh.identity : null;
}

/** The header's own identity: the one read less than a minute ago, or the requester identity, else the worker's. */
async function readHeaderIdentity(accountId: string | undefined, signal: AbortSignal) {
  const fresh = freshIdentity(`${accountId ?? ''}:${sesijaSada().accountRevision}`);
  if (fresh !== null) return fresh as OwnProfileIdentity | null;
  const requester = await ownProfileClientService.read(accountId ?? '', 'narucilac');
  if (signal.aborted) throw new Error('HEADER_PROFILE_READ_RETIRED');
  // The hub uses the requester identity first. Only authoritative absence permits the worker fallback.
  return requester ?? ownProfileClientService.read(accountId ?? '', 'uskocer');
}

/** Own, current-account identity only. Reads never block the header or change its navigation authority. */
export function ActualUserAvatar({ onPress, label = 'Moj profil', expanded }: {
  onPress: (identity: OwnProfileIdentity | null) => void; label?: string; expanded?: boolean;
}) {
  const { user, accountRevision } = useSesija();
  const accountId = user?.id;
  const read = useCallback((signal: AbortSignal) => readHeaderIdentity(accountId, signal), [accountId]);
  const resource = useFocusedResource(read);
  // The header lives as long as the signed-in tabs. When its account goes (signed out, or another one signed in) nothing of that account's photograph
  // stays in memory; a header that is only drawn again for the same account forgets nothing.
  useEffect(() => () => {
    const now = sesijaSada();
    if (now.user?.id !== accountId || now.accountRevision !== accountRevision) { ownPhotoCache.forget(); forgetIdentity(); }
  }, [accountId, accountRevision]);
  // A re-read on every return keeps the face already drawn for this account; only a failed read or another account clears it
  // (owner, 26.11.2026: the photo turned into the letters and back at each tab).
  const known = resource.data?.accountId === accountId ? resource.data : null;
  // Every tab draws its own header: the last face read is kept for the whole app, for this account and revision only.
  const scope = `${accountId ?? ''}:${accountRevision}`;
  const remembered = rememberIdentity(scope, known && !resource.loading && !resource.error ? known : null) as typeof known;
  const identity = resource.error ? null : (!resource.loading ? known : null) ?? remembered;
  const fallback = <Avatar initials={inicijali(identity?.ime)} size={ROOT_AVATAR_SIZE} />;
  return <Press accessibilityRole="button" accessibilityLabel={label} accessibilityState={expanded === undefined ? undefined : { expanded }}
    accessibilityValue={identity?.ime ? { text: identity.ime } : undefined} onPress={() => onPress(identity)} hitSlop={0} style={s.target}>
    <View accessible={false} importantForAccessibility="no-hide-descendants" accessibilityElementsHidden style={s.portraitWrapper}>
      <View style={s.portrait}>
        {/* The person's own photograph: remembered in memory while the app stays in front (ownPhotoCache), so coming back to a tab
            draws it at once instead of the letter that stands in for it while it is read. */}
        {identity?.profileId ? <ProfilePhoto key={`${accountId}:${accountRevision}:${identity.profileId}`}
          profileId={identity.profileId} size={ROOT_AVATAR_SIZE} fallback={fallback} own /> : fallback}
      </View>
    </View>
  </Press>;
}

const s = StyleSheet.create({
  target: { width: TARGET, height: TARGET, flexShrink: 0, alignItems: 'center', justifyContent: 'center' },
  portraitWrapper: {
    width: ROOT_AVATAR_SIZE + 4,
    height: ROOT_AVATAR_SIZE + 4,
    borderRadius: sys.radius.pill,
    borderWidth: 2,
    borderColor: sys.color.green,
    alignItems: 'center',
    justifyContent: 'center',
    backgroundColor: sys.color.surface,
    shadowColor: sys.color.green,
    shadowOffset: { width: 0, height: 2 },
    shadowOpacity: 0.15,
    shadowRadius: 6,
    elevation: 3,
  },
  portrait: { width: ROOT_AVATAR_SIZE, height: ROOT_AVATAR_SIZE, borderRadius: sys.radius.pill, overflow: 'hidden' },
});
