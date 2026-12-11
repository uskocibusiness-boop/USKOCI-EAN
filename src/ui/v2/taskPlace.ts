import type { NeedTaskGeographyPoint } from '../../contracts/needFactsV2';
import { acceptsRemoteAlternative, type MarketplaceItem } from '../../data/marketplaceView';

/** Public place shared by task cards, review, application and sharing. */
export function taskPlace(item: Pick<MarketplaceItem, 'detalji' | 'podrucjeTekst'>): { remote: boolean; text: string } {
  if (item.detalji?.rezimLokacije === 'REMOTE') return { remote: true, text: 'Na daljinu' };
  const geography = item.detalji?.geografija;
  if (geography?.mode === 'POINT_TO_POINT' || geography?.mode === 'MULTI_STOP') {
    const from = publicName(geography.start);
    if (from) return { remote: false, text: from };
  }
  return { remote: false, text: acceptsRemoteAlternative(item) ? `${item.podrucjeTekst} · ili na daljinu` : item.podrucjeTekst };
}
const publicName = (point: NeedTaskGeographyPoint | undefined) => point?.label?.trim() || point?.area?.trim() || point?.city?.trim() || null;
