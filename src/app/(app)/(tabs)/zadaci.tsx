import { useSesija } from '../../../store/sesija';
import { DiscoveryV1Route } from '../../../ui/v2/discovery/DiscoveryV1Route';

/** Zadaci: one PAGE/MAP/PLACES reader for the list, map and Za mene. */
export default function Zadaci() {
  const { user, accountRevision } = useSesija();
  return <DiscoveryV1Route key={`${user?.id ?? ''}:${accountRevision}`} />;
}
