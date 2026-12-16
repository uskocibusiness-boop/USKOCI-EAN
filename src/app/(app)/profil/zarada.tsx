import { useCallback, useRef, useState } from 'react';
import { router, useFocusEffect } from 'expo-router';
import { useIzvor } from '../../../store/uloga';
import { EarningsView, earningsOf, type Earnings } from '../../../ui/workerProfile/EarningsPresentation';

/** "Moja zarada": read on each visit from the person's own Dogovori; nothing is stored or sent. */
export default function EarningsRoute() {
  const source = useIzvor();
  const focus = useRef<object | null>(null), navigating = useRef(false);
  const [earnings, setEarnings] = useState<Earnings | null>(null);
  const [loading, setLoading] = useState(false), [error, setError] = useState(false);
  const read = useCallback((owner: object) => {
    setLoading(true); setError(false);
    source.mojiDogovori({ scope: 'ALL' }).then(items => { if (focus.current === owner) setEarnings(earningsOf(items)); })
      .catch(() => { if (focus.current === owner) setError(true); })
      .finally(() => { if (focus.current === owner) setLoading(false); });
  }, [source]);
  useFocusEffect(useCallback(() => {
    const owner = {}; focus.current = owner; navigating.current = false; read(owner);
    return () => { if (focus.current === owner) focus.current = null; };
  }, [read]));
  const navigate = (action: () => void) => { if (!focus.current || navigating.current) return; navigating.current = true; action(); };
  return <EarningsView earnings={earnings} loading={loading} error={error && !earnings}
    onBack={() => navigate(() => router.canGoBack() ? router.back() : router.replace('/profil/radnik'))}
    onOpen={id => navigate(() => router.push({ pathname: '/dogovor/[id]', params: { id } }))}
    onRetry={() => { if (focus.current) read(focus.current); }} />;
}
