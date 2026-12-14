/**
 * An amount of money, written the one way this app writes it.
 *
 * Ten places built this string by hand — `${n.toLocaleString('sr-Latn-RS')} RSD` — across the
 * client services, both fake sources, the task presentation and the intake card. Nine agreed. The
 * tenth, in the fake source's candidate list, was `${k.cenaRsd} RSD`: no separator at all, so one
 * screen said "18000 RSD" while every other said "18.000 RSD".
 *
 * That is the same shape of defect the Serbian plural had, for the same reason: a rule everybody
 * knows is a rule everybody rewrites, and the copy that drifts is the one nobody is looking at.
 *
 * `sr-Latn-RS` groups with a full stop, which is what Serbian expects: 18.000, not 18,000.
 */
const LOCALE = 'sr-Latn-RS';

/** The grouped number alone, for a place that already says the currency some other way. */
export function iznos(value: number): string {
  return Number.isFinite(value) ? value.toLocaleString(LOCALE) : '';
}

/**
 * The amount as a person reads it: "18.000 RSD".
 *
 * A currency other than dinars is passed explicitly, because the Agreement projection carries one
 * and this must not quietly relabel it.
 */
export function novac(value: number, valuta = 'RSD'): string {
  const grouped = iznos(value);
  if (!grouped) return '';
  if (valuta === 'EUR' || valuta === '€') return `${grouped} €`;
  return `${grouped} ${valuta}`;
}

/** O-34 (owner, 06.12.2026): a total for several places also says what one place gets ("2.000 RSD po osobi"); nothing is converted
 * or stored, and a share that does not divide evenly is said as "oko". Null for one person or an amount that is not a whole positive. */
export function udeoPoOsobi(total: number | null | undefined, people: number | null | undefined, valuta = 'RSD'): string | null {
  if (!Number.isSafeInteger(total) || (total as number) <= 0 || !Number.isSafeInteger(people) || (people as number) < 2) return null;
  const each = (total as number) / (people as number);
  return `${Number.isInteger(each) ? '' : 'oko '}${novac(Math.round(each), valuta)} po osobi`;
}

/** An agreed amount that was never saved, said in words wherever an amount would stand; never "0 RSD". */
export const BEZ_IZNOSA = 'Iznos nije sačuvan';

/** An application or accepted agreement keeps its own unit. Missing legacy
 * metadata cannot be reconstructed from today's task or silently mean TOTAL. */
export function applicationPriceBasisText(basis: 'TOTAL' | 'HOURLY' | null | undefined): string {
  return basis === 'HOURLY' ? '/sat po osobi'
    : basis === 'TOTAL' ? 'ukupno' : 'način obračuna nije potvrđen';
}

/** A single submitted/accepted offer, never a task budget or a sum across different agreements.
 * HOURLY is stored per person, so its compact row can show the hourly amount for exactly the people in that offer.
 * TOTAL already covers those people. Unknown units/counts stay unconverted; expired prices are handled by the caller.
 */
export function compactApplicationPrice(price: { iznos: number; valuta: string; prikaz: string } | null | undefined,
  basis: 'TOTAL' | 'HOURLY' | null | undefined, people?: number | null): { amount: string; basis: string } | null {
  const amount = price?.prikaz?.trim();
  if (!price || !amount || !Number.isFinite(price.iznos) || price.iznos <= 0) return null;
  if (basis === 'HOURLY' && price.valuta?.trim() && Number.isSafeInteger(price.iznos) && Number.isSafeInteger(people) && (people as number) > 1) {
    const hourly = price.iznos * (people as number);
    if (Number.isSafeInteger(hourly)) return { amount: novac(hourly, price.valuta), basis: '/sat' };
  }
  return { amount, basis: applicationPriceBasisText(basis) };
}

/** One price format everywhere (owner 22.11.2026): "1.200 RSD/sat po osobi", "5.000 RSD ukupno". */
export function cenaSaOsnovom(prikaz: string, basis: 'TOTAL' | 'HOURLY' | null | undefined): string {
  const text = applicationPriceBasisText(basis);
  return text.startsWith('/') ? `${prikaz}${text}` : basis === 'TOTAL' ? `${prikaz} ${text}` : `${prikaz} · ${text}`;
}
