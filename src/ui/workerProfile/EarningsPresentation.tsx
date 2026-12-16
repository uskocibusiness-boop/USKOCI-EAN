import { StyleSheet, View } from 'react-native';
import type { DogovorProjekcija } from '../../contracts/projections';
import { novac } from '../../lib/novac';
import { T } from '../Text';
import { Press } from '../Press';
import { Glyph } from '../system/Glyph';
import { FactArt } from '../system/FactArt';
import { Screen } from '../system/Screen';
import { ruleWidth } from '../system/layout';
import { sys } from '../system/tokens';
import { AccountHeader } from '../profile/AccountHeader';
import { StateView } from '../system/StateView';

/**
 * "Moja zarada" (V30, owner 15.12.2026): a private record of the work done through USKOČI, from the person's own Dogovori
 * where they jumped in. Only known fixed amounts are added up; an hourly rate has no recorded hours, so it is counted apart.
 * Nothing here is a payment or a platform charge: the first release takes no money.
 */
export type Earnings = {
  realized: { total: number; items: DogovorProjekcija[] };
  agreed: { total: number; items: DogovorProjekcija[] };
  /** Collaborations whose final amount is not known (hourly or without an amount). */ unknown: number;
};

export function earningsOf(items: readonly DogovorProjekcija[]): Earnings {
  const mine = items.filter(item => item.ucesnici.some(person => person.viSte && person.uloga === 'uskocer'));
  const fixed = (item: DogovorProjekcija) => item.osnovaCene !== 'HOURLY' && item.cena.iznos > 0;
  const realizedAll = mine.filter(item => item.stanje === 'COMPLETED');
  const agreedAll = mine.filter(item => item.stanje === 'CONFIRMED' || item.stanje === 'AWAITING_REQUESTER');
  const realized = realizedAll.filter(fixed), agreed = agreedAll.filter(fixed);
  const sum = (list: DogovorProjekcija[]) => list.reduce((total, item) => total + item.cena.iznos, 0);
  return { realized: { total: sum(realized), items: realized }, agreed: { total: sum(agreed), items: agreed },
    unknown: realizedAll.length + agreedAll.length - realized.length - agreed.length };
}

const count = (n: number) => {
  const one = n % 10 === 1 && n % 100 !== 11, few = [2, 3, 4].includes(n % 10) && ![12, 13, 14].includes(n % 100);
  return `${n} ${one ? 'saradnja' : few ? 'saradnje' : 'saradnji'}`;
};

export function EarningsView({ earnings, loading, error, onBack, onOpen, onRetry }: {
  earnings: Earnings | null; loading: boolean; error: boolean;
  onBack: () => void; onOpen: (agreementId: string) => void; onRetry: () => void;
}) {
  const other = (item: DogovorProjekcija) => item.ucesnici.find(person => !person.viSte)?.ime ?? '';
  const row = (item: DogovorProjekcija) => <Press key={item.id} accessibilityRole="button"
    accessibilityLabel={`${item.naslov}, ${other(item)}, ${novac(item.cena.iznos)}`} onPress={() => onOpen(item.id)} style={s.row}>
    <View style={s.rowCopy}>
      <T variant="bodyStrong" numberOfLines={2}>{item.naslov}</T>
      <T variant="note" tone="muted" numberOfLines={1}>{[other(item), item.vremeTekst].filter(Boolean).join(' · ')}</T>
      <View style={s.amount}><FactArt kind="money" size={22} cut="art" /><T variant="bodyStrong">{novac(item.cena.iznos)}</T>
        <T variant="note" tone="muted">ukupno</T></View>
    </View>
    <Glyph name="caret-right" size={18} tone="muted" />
  </Press>;
  return <Screen kind="detail" background="wash" contentStyle={s.content} header={<AccountHeader title="Moja zarada" onBack={onBack} />}>
    {!earnings ? <StateView kind={error ? 'error' : 'loading'} title={error ? 'Zarada trenutno nije dostupna.' : 'Učitavamo zaradu…'}
      primary={error ? { label: 'Pokušajte ponovo', onPress: onRetry } : undefined} /> : <>
      <View style={s.card}>
        <View style={s.private}><Glyph name="lock" size={14} tone="muted" /><T variant="meta" tone="muted">Samo Vi vidite ovu evidenciju</T></View>
        <T variant="note" tone="muted">Realizovano · poznati fiksni iznosi</T>
        <T style={s.big}>{novac(earnings.realized.total)}</T>
        <T variant="note" tone="muted">{count(earnings.realized.items.length)}</T>
        <View style={s.rule} />
        <T variant="note" tone="muted">Dogovoreno · aktivne saradnje</T>
        <T style={s.mid}>{novac(earnings.agreed.total)}</T>
        <T variant="note" tone="muted">{count(earnings.agreed.items.length)}</T>
        {earnings.unknown ? <><View style={s.rule} />
          <T variant="note" tone="muted">{earnings.unknown === 1 ? '1 saradnja nema utvrđen konačan iznos.' : `${earnings.unknown} saradnje nemaju utvrđen konačan iznos.`} Satnice nisu uračunate bez evidencije rada.</T></> : null}
      </View>
      {earnings.realized.items.length ? <View style={s.section}><T variant="heading" accessibilityRole="header">Realizovane saradnje</T>
        {earnings.realized.items.map(row)}</View> : null}
      {earnings.agreed.items.length ? <View style={s.section}><T variant="heading" accessibilityRole="header">Aktivni Dogovori</T>
        {earnings.agreed.items.map(row)}</View> : null}
      {!earnings.realized.items.length && !earnings.agreed.items.length
        ? <T variant="note" tone="muted">Kada uskočite i dogovorite posao, ovde ćete videti dogovorene i realizovane iznose.</T> : null}
    </>}
    {loading && earnings ? <T variant="meta" tone="muted" accessibilityLiveRegion="polite">Osvežavamo…</T> : null}
  </Screen>;
}

const s = StyleSheet.create({
  content: { gap: sys.space.lg },
  card: { backgroundColor: sys.color.surface, borderRadius: 20, padding: sys.space.base, gap: 4 },
  private: { flexDirection: 'row', alignItems: 'center', gap: 6, marginBottom: sys.space.xs },
  big: { fontSize: 28, lineHeight: 34, fontWeight: '700', color: sys.color.green },
  mid: { fontSize: 22, lineHeight: 28, fontWeight: '600', color: sys.color.ink },
  rule: { height: ruleWidth, backgroundColor: sys.color.line, marginVertical: sys.space.sm },
  section: { gap: sys.space.sm },
  row: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md, backgroundColor: sys.color.surface, borderRadius: 16,
    padding: sys.space.md },
  rowCopy: { flex: 1, minWidth: 0, gap: 4 },
  amount: { flexDirection: 'row', alignItems: 'center', gap: 6 },
});
