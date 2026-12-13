import { router, useLocalSearchParams } from 'expo-router';
import { uuid } from '../../data/serverReceipt';
import { useSesija } from '../../store/sesija';

import { SafetyScreen } from '../../ui/safety/SafetyScreen';
import { SettingsScreen } from '../../ui/settings/SettingsPresentation';
import { StateView } from '../../ui/system/StateView';

export default function SafetyRoute() {
  const p = useLocalSearchParams<{ targetAccountId?: string; needId?: string; agreementId?: string; profileId?: string }>();
  const { user, accountRevision } = useSesija();
  // Your own account is a person, just not one this screen acts on: "Nije izabrana osoba" was not what happened there.
  const own = !!user?.id && p.targetAccountId === user.id;
  if (!uuid(p.targetAccountId) || own || (p.needId !== undefined && !uuid(p.needId)) ||
      (p.agreementId !== undefined && !uuid(p.agreementId))) return <SettingsScreen title="Bezbednost"
        onBack={() => router.canGoBack() ? router.back() : router.replace('/profil')}>
        {/* Reached with no usable target (a stale link, a hand-typed route, your own account): say what opens it and
            where, and offer the one place on this side of the app where the people you block are. */}
        <StateView kind="empty" art="shield" title={own ? 'Ovo je Vaš nalog' : 'Nije izabrana osoba'}
          body={own ? 'Prijavu i blokiranje pokrećete sa profila druge osobe, iz zadatka ili iz Dogovora.'
            : 'Prijavu ili blokiranje pokrećete sa profila osobe, iz zadatka ili iz Dogovora.'}
          quiet={{ label: 'Blokirane osobe', onPress: () => router.replace('/profil/blokirani') }} />
      </SettingsScreen>;
  // Pass only the profile identity. The server supplies its authorized display name.
  const profileId = uuid(p.profileId) ? p.profileId : undefined;
  return <SafetyScreen key={`${user?.id}:${accountRevision}:${p.targetAccountId}:${p.needId ?? ''}:${p.agreementId ?? ''}`}
    targetAccountId={p.targetAccountId} needId={p.needId ?? null} agreementId={p.agreementId ?? null} {...(profileId ? { profileId } : {})} />;
}
