import type { ReactNode } from 'react';
import { StyleSheet, View } from 'react-native';
import type { JavniProfilPoverenje, JavniProfilProjekcija } from '../../contracts/projections';
import type { PublicWorkTrust } from '../../data/workTrustClientService';
import { inicijali } from '../../lib/inicijali';
import { plural } from './plural';
import { NEW_RATING, ratingFigure, type Figure } from '../profile/ProfileFigures';
import { publicTrustFacts } from '../profile/workTrustModel';
import { ProductSheet } from '../product/ProductSheet';
import { Press } from '../Press';
import { T } from '../Text';
import { Avatar, FaceEdge } from './Avatar';
import { FactArt } from './FactArt';
import { FactRow } from './FactRow';
import { layout } from './layout';
import { ListRow } from './ListRow';
import { StateView } from './StateView';
import { sys } from './tokens';

/** `notFound` is set only after a successful read returned no public projection; a failed read stays recoverable. */
export type PublicProfileState = { loading: boolean; data: JavniProfilProjekcija | null; notFound?: boolean;
  refreshing?: boolean; refreshError?: boolean } | null;
/** PKG-047 (F05): the one entry into report/block from a profile. The screen owns the read that turns
 *  this profile into the person behind it; the sheet only offers it and shows what came back. */
export type SafetyEntry = { onPress: () => void; busy: boolean; error: string | null };
/** The label of the safety entry, the same words as the "···" row of a task (review of step 5b). */
export const SAFETY_LABEL = 'Prijavite ili blokirajte osobu';

/**
 * The trust block of a worker profile (PROFILE-TRUST, 2026-10-07; R30), as the SERVER answered it (`rpc_public_work_trust_v1`):
 * how many Dogovori the person made and finished, how reliably they come as agreed (a percentage from five Dogovori) and since when
 * they are here. Who may read the last three is the owner's privacy decision, and the server answers it: for a visitor it is `HIDDEN`
 * today (only the person themself reads them), and the sheet then draws NOTHING about them: no row, no placeholder, no word about what
 * is hidden. A caller that needs this optional fact reads it only when the sheet opens; without it the sheet draws no trust row.
 */
export type PublicProfileTrust = PublicWorkTrust | null | undefined;

/** The face of the sheet: 72, centred, with the sticker edge (8 Oct 2026, "Lice i tri broja"; the owner's own profile has the same shape at 96). */
const FACE = 72;

/**
 * The rating of a person as a figure of the sheet: the average with the count it stands on, the words "Nova ocena" when the server says
 * there are no reviews, and NOTHING when it says neither (the rating is not available): a figure the server did not return is not drawn.
 */
export function publicRatingFigure(trust: JavniProfilPoverenje): Figure | null {
  if (trust.recenzijeDostupne && trust.brojRecenzija === 0) return NEW_RATING;
  if (trust.ocenaDostupna && typeof trust.ocenaProsek === 'number' && Number.isFinite(trust.ocenaProsek)) {
    const counted = trust.recenzijeDostupne && typeof trust.brojRecenzija === 'number' && trust.brojRecenzija > 0;
    return ratingFigure(trust.ocenaProsek, counted ? trust.brojRecenzija as number : null);
  }
  return null;
}

/**
 * A person's public profile as a sheet over the screen it was opened from (owner decision 3, 2026-09-16; moved onto the
 * one sheet engine in step 7, 2026-09-24, where it was a hand-made page modal). The person's name is the sheet's title —
 * nothing above it says "Javni profil" once the name is known (owner rule, 2026-09-23: say who they are, not where you
 * are). Presentation over the existing `javniProfil` read: a rating, a review count or a verified identity appear solely
 * when the server marks them available. The caller owns the read and its guards.
 *
 * The latest ROOT contract adds the aggregate number of completed agreements to the public profile. It still does not expose city,
 * work area, services, address, pin, individual task history, agreed count or attendance reliability. The face, own summary,
 * account rating and server-authorized written reviews remain as in O-04. "Identitet je potvrđen" (only when true) and
 * "Na USKOČI-ju od ..." (only when the server lets this viewer have it) remain, as `FactRow`s. Nothing here is a control except the
 * safety entry, which is last and red: no row opens another person's private received ratings.
 *
 * Reporting and blocking are rare, so they close the sheet's content, apart from the facts by the sheet's own spacing and not by a
 * line: one row that names the person's action ("Prijavite ili blokiraj osobu") and says the report is private. The row keeps the
 * entry's busy and error states.
 */
export function PublicProfileSheet({ state, onClose, onRetry, photo, safety, trust }: {
  state: PublicProfileState; onClose: () => void; onRetry: () => void;
  /** The public portrait at the size asked for (72); its initials stand-in has the same size. */
  photo?: (profileId: string, size?: number, fallback?: ReactNode) => ReactNode;
  safety?: SafetyEntry;
  /** The trust read of this person (see `PublicProfileTrust`). Left out, or HIDDEN: nothing of it is drawn. */
  trust?: PublicProfileTrust;
}) {
  if (!state) return null;
  const profile = state.loading ? null : state.data, facts = profile?.poverenje;
  const name = profile ? profile.ime?.trim() || 'Ime nije dostupno' : null;
  const initials = profile ? inicijali(profile.ime) : null;
  // Present only when the person wrote something; shown exactly as written.
  const about = profile?.biografija && profile.biografija.trim() ? profile.biografija : null;
  // The public sheet is also used by the offline Design Lab. Load the data-reading child only for an admitted profile.
  const CommentsSection = profile
    // eslint-disable-next-line @typescript-eslint/no-require-imports -- loaded only when needed (native module / data child)
    ? (require('../reviews/ReviewCommentsSection') as typeof import('../reviews/ReviewCommentsSection')).ReviewCommentsSection
    : null;
  return <ProductSheet title={name ?? 'Javni profil'} closeLabel="Zatvorite javni profil" backdropHint="Zatvara javni profil." onClose={onClose}>
    {() => state.loading ? <PublicProfileLoading />
      : !profile && state.notFound ? <StateView kind="empty" art="person" title="Javni profil nije pronađen."
        body="Nema podataka za javni prikaz ovog profila." />
      : !profile ? <StateView kind="error" title="Javni profil trenutno nije dostupan." body="Proverite vezu i pokušajte ponovo."
        primary={{ label: 'Pokušajte ponovo', onPress: onRetry }} />
      : <View style={s.content}>
        {state.refreshing ? <T variant="note" tone="muted" accessibilityLiveRegion="polite">Osvežavamo javni profil…</T>
          : state.refreshError ? <View style={s.refreshNotice}>
            <T variant="note" tone="muted" accessibilityLiveRegion="polite">Javni profil nije osvežen. Prikazani su poslednji učitani podaci.</T>
            <Press accessibilityRole="button" accessibilityLabel="Osvežite javni profil" onPress={onRetry} style={s.retry}>
              <T variant="label" style={s.retryText}>Osvežite javni profil</T>
            </Press>
          </View> : null}
        {/* V30: the face on the left, the rating and the finished count beside it, a hairline under them. */}
        <View style={s.identity}>
          <View testID="public-profile-portrait" accessible={false} importantForAccessibility="no-hide-descendants" accessibilityElementsHidden>
            <FaceEdge>{photo?.(profile.profilId, FACE) ?? <Avatar initials={initials} size={FACE} />}</FaceEdge>
          </View>
          {facts ? <TrustFigures facts={facts} /> : null}
        </View>
        {profile.naslov ? <T variant="heading" style={s.ink}>{profile.naslov}</T> : null}
        <View style={s.rule} />
        {about ? <View style={s.section}>
          <T accessibilityRole="header" variant="heading" style={s.ink}>O meni</T>
          <T selectable variant="body" style={s.ink}>{about}</T>
        </View> : null}
        {facts ? <Confirmations facts={facts} trust={trust} /> : null}
        {/* The D12 server alone chooses which written reviews this visitor may read; a denied/null response draws nothing. */}
        {CommentsSection ? <CommentsSection profileId={profile.profilId}
          photo={photo ? (authorProfileId, size, fallback) => photo(authorProfileId, size, fallback) ?? fallback : undefined} /> : null}
        {safety ? <View>
          {/* A command with its words in red and its arrow: it opens the report, so the row says where it goes. */}
          <ListRow leading={<FactArt kind="shield" size={32} muted />} title={safety.busy ? 'Otvaramo…' : SAFETY_LABEL} tone="danger" arrow last
            subtitle="Osoba koju prijavljujete ne vidi prijavu." disabled={safety.busy} onPress={safety.onPress}
            accessibilityLabel={`${SAFETY_LABEL}: ${name}`}
            accessibilityHint="Otvara prijavu ili blokiranje osobe. Osoba koju prijavljujete ne vidi Vašu prijavu." />
          {safety.error ? <T accessibilityRole="alert" accessibilityLiveRegion="polite" variant="note" tone="danger">{safety.error}</T> : null}
        </View> : null}
      </View>}
  </ProductSheet>;
}

/** The initial skeleton follows the actual portrait, two public figures and biography. It never invents a rating or count. */
function PublicProfileLoading() {
  return <View testID="public-profile-loading" accessible accessibilityRole="text" accessibilityLabel="Učitavamo javni profil…"
    accessibilityState={{ busy: true }} accessibilityLiveRegion="polite" style={s.content}>
    <View style={s.identity} accessible={false} importantForAccessibility="no-hide-descendants" accessibilityElementsHidden>
      <View style={s.skeletonPortrait} />
      <View style={s.skeletonFigures}><View style={s.skeletonFigure} /><View style={s.skeletonFigure} /></View>
    </View>
    <View style={s.section} accessible={false} importantForAccessibility="no-hide-descendants" accessibilityElementsHidden>
      <View style={s.skeletonSubtitle} /><View style={s.skeletonLine} /><View style={s.skeletonLine} />
    </View>
  </View>;
}

/**
 * Show the server's aggregate completed-agreement count beside the account rating, without exposing individual agreements.
 */
function TrustFigures({ facts }: { facts: JavniProfilPoverenje }) {
  const rating = publicRatingFigure(facts);
  const finished = facts.zavrseniBroj;
  const completed = Number.isSafeInteger(finished) && finished >= 0
    ? { value: finished.toLocaleString('sr-Latn-RS'), label: plural(finished, 'završen Dogovor', 'završena Dogovora', 'završenih Dogovora').replace(/^\S+\s/u, '') }
    : null;
  if (!rating && !completed) return null;
  return <View testID="public-profile-figures" style={s.figures}>
    {rating ? <InlineFigure figure={rating} testID="public-profile-figure-rating" /> : null}
    {completed ? <InlineFigure figure={completed} testID="public-profile-figure-finished" /> : null}
  </View>;
}

/** One figure beside the face: the value (with the star for a rating) over its small label, as in V30. */
function InlineFigure({ figure, testID }: { figure: Figure; testID?: string }) {
  const spoken = figure.spoken ?? `${figure.value ?? figure.word ?? ''} ${figure.label}`.trim();
  return <View testID={testID} accessible accessibilityRole="text" accessibilityLabel={spoken}>
    {figure.value ? <View style={s.valueRow}>
      {figure.star ? <FactArt kind="star" size={16} /> : null}
      <T variant="heading" style={s.ink}>{figure.value}</T>
    </View> : <T variant="bodyStrong" style={s.ink}>{figure.word}</T>}
    <T variant="note" tone="muted">{figure.label}</T>
  </View>;
}

/**
 * What the profile confirms, one `FactRow` each with its picture, in a group with the screen's own spacing between them (no line, no
 * box): a verified identity only when the server reports it, and what the trust read returned for a viewer it lets read it ("Dogovoreno N
 * zadataka", "Na USKOČI-ju od ..."). Neither the number of applications nor anything the server does not carry is here.
 */
function Confirmations({ facts, trust }: { facts: JavniProfilPoverenje; trust?: PublicProfileTrust }) {
  const verified = facts.verifikacijaIdentitetaDostupna && facts.identitetVerifikovan;
  const more = publicTrustFacts(trust);
  if (!verified && !more?.since) return null;
  return <View testID="public-profile-facts" style={s.facts}>
    {verified ? <FactRow size="detail" art="shield" testID="public-profile-fact-verified" value="Identitet je potvrđen" /> : null}
    {more?.since ? <FactRow size="detail" art="calendar" testID="public-profile-fact-since" value={more.since} /> : null}
  </View>;
}

const s = StyleSheet.create({
  ink: { color: sys.color.ink },
  content: { gap: layout.section, paddingTop: sys.space.sm, paddingBottom: sys.space.sm },
  // The face and the person's own line stand in one centred column: a long line wraps and stays centred.
  identity: { flexDirection: 'row', alignItems: 'center', gap: sys.space.lg, paddingHorizontal: sys.space.sm },
  figures: { flex: 1, gap: sys.space.sm },
  valueRow: { flexDirection: 'row', alignItems: 'center', gap: sys.space.xs },
  rule: { height: StyleSheet.hairlineWidth, backgroundColor: sys.color.line },
  facts: { gap: layout.group },
  section: { gap: sys.space.md },
  refreshNotice: { gap: sys.space.xs },
  retry: { alignSelf: 'flex-start', minHeight: 48, justifyContent: 'center', paddingHorizontal: sys.space.sm },
  retryText: { color: sys.color.green },
  skeletonPortrait: { width: FACE, height: FACE, borderRadius: FACE / 2, backgroundColor: sys.color.wash },
  skeletonFigures: { flex: 1, gap: sys.space.sm },
  skeletonFigure: { width: '50%', height: 32, borderRadius: sys.radius.control, backgroundColor: sys.color.wash },
  skeletonSubtitle: { width: '28%', height: 20, borderRadius: sys.radius.control, backgroundColor: sys.color.wash },
  skeletonLine: { height: 16, borderRadius: sys.radius.control, backgroundColor: sys.color.wash },
});
