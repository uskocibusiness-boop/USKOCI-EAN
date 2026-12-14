import { memo } from 'react';
import { StyleSheet, View } from 'react-native';
import Animated from 'react-native-reanimated';
import { T } from '../Text';
import { Press } from '../Press';
import { Surface } from '../system/Surface';
import { FactArt } from '../system/FactArt';
import { FACT_ROW_ART, FactRow } from '../system/FactRow';
import { Avatar, type AvatarSize } from '../system/Avatar';
import { Glyph } from '../system/Glyph';
import { Appear } from '../system/Appear';
import { sys } from '../system/tokens';
import { ProfilePhoto } from '../media/ContextPhotos';
import { usePressLift } from '../system/usePressLift';
import { useLayoutClass } from '../system/textScale';
import { osoba } from '../system/plural';
import { applicationPriceBasisText, compactApplicationPrice } from '../../lib/novac';
import { MoneyLine, recordTitle } from '../v2/offer/RecordParts';
import type { DogovorProjekcija } from '../../contracts/projections';
import type { AgreementTaskGroup } from './agreementListModel';
import { agreementOutcomeText, agreementTaskSummary, fillText, isLiveAgreement, isRetainedAgreement, type AgreementTaskPerson } from './agreementTaskModel';

const OVERLAP = 12, MAX_FACES = 3;

function Face({ person, size }: { person: { profileId: string | null; initials: string }; size: AvatarSize }) {
  const letters = <Avatar initials={person.initials} size={size} edge />;
  return person.profileId ? <ProfilePhoto profileId={person.profileId} size={size} fallback={letters} /> : letters;
}

/** The chosen people, overlapped: at most three faces, then "···". */
function Faces({ people }: { people: readonly AgreementTaskPerson[] }) {
  const shown = people.slice(0, MAX_FACES);
  return <View style={s.faces}>
    {shown.map((person, index) => <View key={person.agreementId + person.accountId} style={index ? s.overlap : undefined}><Face person={isRetainedAgreement(person.agreement) ? { ...person, profileId: null } : person} size={32} /></View>)}
    {people.length > MAX_FACES ? <T variant="bodyStrong" tone="muted" style={s.dots}>···</T> : null}
  </View>;
}

/**
 * One Dogovor card per task (owner's sketch, 22.11.2026), drawn like the task cards in Zadaci: title; coins with the price and
 * currency; globe ("Na daljinu") or pin with the place; calendar with the date and time or "fleksibilno". At the bottom, left: a
 * V17 names my role above the title; the foot introduces the chosen people for an owner, or the task owner for a worker.
 * An owner's known occupancy remains on the right. A worker's private Dogovori cannot establish
 * how many other people the owner has selected for the task.
 */
export const AgreementTaskCard = memo(function AgreementTaskCard({ group, index, animate, stale = false, onOpen, onRate }: {
  group: AgreementTaskGroup; index: number; animate: boolean; stale?: boolean;
  onOpen: (group: AgreementTaskGroup) => void; onRate?: (item: DogovorProjekcija) => void;
}) {
  const { style: lift, give, settle } = usePressLift();
  const { stacked } = useLayoutClass();
  const task = agreementTaskSummary(group);
  const outcome = agreementOutcomeText(group);
  const attention = stale ? null : task.attention;
  const owner = task.myRole === 'narucilac';
  const fraction = owner && task.total ? `${task.filled}/${task.total}` : null;
  // F-264: the drawn price comes from the same collaboration the spoken price does (a live one first), never a cancelled newer row.
  const priced = task.termsAgreement;
  const pricedCount = group.items.filter(item => !isRetainedAgreement(item) && isLiveAgreement(item)).length
    || group.items.filter(item => !isRetainedAgreement(item)).length;
  const singlePrice = pricedCount === 1 && priced ? compactApplicationPrice(priced.cena, priced.osnovaCene, priced.pokrivenost.popunjeno) : null;
  const amount = singlePrice?.amount ?? priced?.cena.prikaz;
  const basis = singlePrice?.basis ?? (amount && priced ? applicationPriceBasisText(priced.osnovaCene) : null);
  const pricePeople = singlePrice && priced && priced.pokrivenost.popunjeno > 0 ? osoba(priced.pokrivenost.popunjeno)
    : pricedCount > 1 && priced?.osnovaCene === 'TOTAL' ? 'po Dogovoru' : null;
  const priceSame = task.priceCommon;
  const left = { profileId: task.termsRetained ? null : task.owner?.profileId ?? null, initials: task.owner?.initials ?? '', name: task.owner?.name ?? 'Naručilac', line: 'Objavio zadatak' };
  const chosen = task.people.filter(p => isLiveAgreement(p.agreement));
  // A cancelled-only history still identifies its actual counterparties. Retained/erased terms do not trigger profile reads or revive identities.
  const counterparts = (chosen.length ? chosen : task.people).filter(person => !isRetainedAgreement(person.agreement));
  const rateItem = attention?.kind === 'rate' && onRate ? group.items.find(item => !isRetainedAgreement(item) && item.stanje === 'COMPLETED' && item.ocenaMoguca) : undefined;
  const retainedNote = task.retainedCount && !task.termsRetained ? 'Osnovna evidencija ranijih saradnji je sačuvana.' : null;
  const spoken = [task.title, task.termsRetained ? 'Sačuvana evidencija završene saradnje' : null,
    !task.termsRetained && task.priceCommon && amount ? [amount, basis, pricePeople].filter(Boolean).join(' ') : task.priceText,
    task.placeText, task.whenText, owner ? 'Vaš zadatak' : `Objavio: ${left.name}`,
    task.termsRetained ? fillText(task) : fraction ? `popunjeno ${fraction}` : null,
    owner && counterparts.length ? `Saradnja sa: ${counterparts.map(p => p.name).join(', ')}` : null,
    retainedNote, outcome, attention ? attention.title : null].filter(Boolean).join(', ');
  return <Appear index={index} animate={animate}><Animated.View style={lift}>
    <Surface kind="record">
      <Press accessibilityRole="button" accessibilityLabel={`Otvorite Dogovor: ${task.title}`} accessibilityValue={{ text: spoken }}
        onPress={() => onOpen(group)} onPressIn={give} onPressOut={settle} scaleTo={1} style={s.body}>
        <T variant="meta" tone="muted">{owner ? 'Vaš zadatak' : 'Vi uskačete'}</T>
        <T variant="cardTitle" style={recordTitle}>{task.title}</T>
        <View style={s.facts}>
          {task.termsRetained ? <>
            <T variant="note" tone="muted">Uslovi su uklonjeni nakon tri godine. Osnovna evidencija saradnje je sačuvana.</T>
            <FactRow art="calendar" value={task.whenText} />
            <FactRow art="users" value={fillText(task)} />
          </> : <>
          <View style={s.valueWithArt}>
            <View style={s.valueArt}><FactArt kind="money" size={FACT_ROW_ART} /></View>
            <View style={s.valueCopy}>
              {priceSame && amount ? <MoneyLine amount={amount} basis={basis} notes={[pricePeople]} stacked={stacked} />
                : <T variant="note" tone="muted">{task.priceText}</T>}
            </View>
          </View>
          <FactRow art={task.remote ? 'remote' : 'pin'} value={task.placeText} />
          <FactRow art="calendar" value={task.whenText} />
          </>}
        </View>
        {retainedNote ? <T variant="note" tone="muted">{retainedNote}</T> : null}
        {outcome ? <T testID="agreement-outcome" variant="note" tone="muted">{outcome}</T> : null}
        {attention && !rateItem ? <View style={s.attention}><View style={s.dot} />
          <T variant="note" style={s.attentionText} numberOfLines={2}>{attention.title}</T></View> : null}
        {!task.termsRetained && (!owner || counterparts.length > 0 || fraction) ? <View style={[s.foot, stacked && s.footStacked]}>
          {owner ? <View style={[s.person, stacked && s.personStacked]}>
            {counterparts.length === 1 ? <View style={s.face}><Face person={counterparts[0]} size={40} /></View>
              : counterparts.length > 1 ? <Faces people={counterparts} /> : null}
            <View style={s.personText}>
              <T variant="note" style={s.name} numberOfLines={stacked ? undefined : 2}>
                {counterparts.map(person => person.name).join(', ')}
              </T>
            </View>
          </View> : <View style={[s.person, stacked && s.personStacked]}>
            <View style={s.face}><Face person={left} size={40} /></View>
            <View style={s.personText}>
              <T variant="note" style={s.name} numberOfLines={stacked ? undefined : 2}>{left.name}</T>
              <T variant="note" tone="muted" numberOfLines={1}>{left.line}</T>
            </View>
          </View>}
            {fraction ? <View style={s.capacity}>
              <FactArt kind="users" size={24} cut="art" />
              <T variant="note" style={s.capacityFraction}>{fraction}</T>
            </View> : null}
        </View> : null}
      </Press>
      {rateItem ? <Press accessibilityRole="button" accessibilityLabel={`Ocenite saradnju, ${task.title}`} accessibilityHint="Otvara ocenu saradnje."
        onPress={() => onRate?.(rateItem)} onPressIn={give} onPressOut={settle} scaleTo={1} hitSlop={0} style={s.rateFoot}>
        <View style={s.dot} /><T variant="note" style={[s.attentionText, s.flex]}>Ocenite saradnju</T><Glyph name="caret-right" size={20} tone="muted" />
      </Press> : null}
    </Surface>
  </Animated.View></Appear>;
});

const s = StyleSheet.create({
  // The same rhythm as the task cards in Zadaci (TaskRecordBody): 12 between parts, 4 inside the facts.
  body: { gap: sys.space.md },
  facts: { gap: 7 },
  valueArt: { width: FACT_ROW_ART, height: FACT_ROW_ART },
  valueWithArt: { flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: FACT_ROW_ART },
  valueCopy: { flex: 1, minWidth: 0, flexDirection: 'row', flexWrap: 'wrap', alignItems: 'baseline', columnGap: sys.space.sm },
  attention: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm },
  attentionText: { color: sys.color.warn, flexShrink: 1 },
  dot: { width: 8, height: 8, borderRadius: 4, backgroundColor: sys.color.warn },
  foot: { alignSelf: 'stretch', paddingTop: sys.space.md, borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: sys.color.line,
    flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', gap: 10 },
  footStacked: { flexDirection: 'column', alignItems: 'stretch' },
  person: { flex: 1, minWidth: 0, flexDirection: 'row', alignItems: 'center', gap: sys.space.sm },
  personStacked: { flex: 0, width: '100%' },
  face: { width: 40, height: 40, borderRadius: sys.radius.pill, overflow: 'hidden', flexShrink: 0 },
  personText: { flex: 1, minWidth: 0 },
  name: { color: sys.color.ink, fontWeight: '600' },
  faces: { flexDirection: 'row', alignItems: 'center' },
  overlap: { marginLeft: -OVERLAP },
  dots: { marginLeft: 4 },
  capacity: { flexDirection: 'row', alignItems: 'center', gap: 6 },
  capacityFraction: { fontWeight: '600', color: sys.color.ink, fontSize: 14 },
  rateFoot: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm, minHeight: 48, marginTop: sys.space.sm,
    borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: sys.color.line },
  flex: { flex: 1 },
});
