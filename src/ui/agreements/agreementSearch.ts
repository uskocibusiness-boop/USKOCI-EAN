import type { DogovorProjekcija } from '../../contracts/projections';
import { readableTitle } from '../../data/needDetailPresentation';
import { normalizedPlaceText } from '../location/placeText';
import type { AgreementTaskGroup, HistoryFilter } from './agreementListModel';

export const AGREEMENT_SEARCH_MAX_LENGTH = 120;
export const agreementSearchQuery = (query: string) => normalizedPlaceText(query.slice(0, AGREEMENT_SEARCH_MAX_LENGTH));
const searchWords = (query: string) => agreementSearchQuery(query).split(' ').filter(Boolean);

function matchesWords(item: DogovorProjekcija, words: readonly string[]): boolean {
  if (!words.length) return true;
  const other = item.ucesnici.find(person => !person.viSte);
  const displayed = [readableTitle(item.naslov), other?.ime ?? '', item.rezim === 'DALJINSKI' ? 'Na daljinu' : item.putanjaTekst ?? ''];
  const tokens = normalizedPlaceText(displayed.join(' ')).split(' ');
  return words.every(word => tokens.some(token => token.startsWith(word)));
}

/** Only the three already rendered facts. Never stringify a private projection:
 * IDs, exact address, coordinates, phone, messages and hidden source fields are
 * deliberately not search metadata. A remote job ignores an old physical label. */
export function agreementMatchesSearch(item: DogovorProjekcija, query: string): boolean {
  // Word prefixes keep short names meaningful: Ana must not match 'stana'.
  return matchesWords(item, searchWords(query));
}

/** Filter whole groups AFTER role/lifecycle grouping, retaining accepted siblings
 * and capacity counts. A completed-only history search cannot match cancelled text. */
export function agreementGroupMatchesSearch(group: AgreementTaskGroup, query: string, outcome: HistoryFilter = 'all'): boolean {
  const words = searchWords(query);
  if (!words.length) return true;
  return group.items.some(item => (outcome === 'all' || item.stanje === (outcome === 'completed' ? 'COMPLETED' : 'CANCELLED'))
    && matchesWords(item, words));
}
