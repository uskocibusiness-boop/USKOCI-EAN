import { useCallback, useRef, useState } from 'react';
import { router, useFocusEffect } from 'expo-router';
import { requesterProfileClientService } from '../../../data/requesterProfileClientService';
import { workerAreasLabel } from '../../../contracts/workerAreas';
import { useFocusedResource } from '../../../hooks/useFocusedResource';
import { useOwnedEditor } from '../../../hooks/useOwnedEditor';
import { useUnsavedProfileBack } from '../../../hooks/useUnsavedProfileBack';
import { inicijali } from '../../../lib/inicijali';
import { useSesija } from '../../../store/sesija';
import { useIzvor } from '../../../store/uloga';
import { ProfilePhoto } from '../../../ui/media/ContextPhotos';
import { SettingsScreen } from '../../../ui/settings/SettingsPresentation';
import { Avatar } from '../../../ui/system/Avatar';
import { StateView } from '../../../ui/system/StateView';
import { QuietReadState } from '../../../ui/v2/QuietReadState';
import { DisplayNameForm, type NameSaveControl } from '../../../ui/profile/DisplayNameForm';
import { EDIT_PHOTO, NameSaveButton, ProfileFactRows, ProfilePhotoBlock, VisibilityNote, type AboutView, type CityView } from '../../../ui/profile/ProfileEditPresentation';
import { rememberAiCorrection } from '../../../data/aiCorrectionIntent';
import { T } from '../../../ui/Text';

/**
 * Lični podaci (T4a, 2026-10-07; "Izmenite profil" until the product draft the owner approved on 8 Oct 2026, P2). The pencil on the profile opens this, and it
 * is more than the name: the photo (the screen that already exists), the name (one field; its "Sačuvajte" stands in the bar and only once the name has changed),
 * "O meni" and the city (the work profile's, shown as written and opened where they are changed) and, in one sentence, what other people can see. The name is
 * the only thing saved HERE, by the same revision-bound save as before; nothing else is written from this screen, and no text is made up for a part that is
 * empty.
 *
 * ONE NAME (owner, 8 Oct 2026): a single revision-bound RPC updates both owned
 * profile rows in one transaction and returns one confirmed receipt.
 */
export default function PersonalProfile() {
  const { user, accountRevision } = useSesija();
  return <OwnedPersonalProfile key={`${user?.id}:${accountRevision}`} />;
}
function OwnedPersonalProfile() {
  const { user, accountRevision } = useSesija();
  const read = useCallback(() => requesterProfileClientService.read(), []);
  const editor = useOwnedEditor(read);
  const [dirty, setDirty] = useState(false);
  const dirtyNow = useRef(false);
  const leave = useUnsavedProfileBack({ dirty: !!editor.data && dirty, busy: editor.busy, uncertain: editor.uncertain,
    revision: editor.data?.revision ?? null, onBack: () => router.canGoBack() ? router.back() : router.replace('/profil') });
  const check = () => { void editor.refresh(); };
  // The bar's "Sačuvajte": reported by the name form, drawn here, there only while the name differs from the saved one.
  const [nameSave, setNameSave] = useState<NameSaveControl | null>(null);
  // "O meni" and the work area's city belong to the work profile, so they are read the way the work profile screen reads it.
  const izvor = useIzvor();
  const work = useFocusedResource(useCallback(() => izvor.mojRadnikProfil(), [izvor]));
  const about: AboutView = work.loading ? { kind: 'loading' } : work.error ? { kind: 'error' } : !work.data ? { kind: 'none' }
    : work.data.biografija.trim() ? { kind: 'text', text: work.data.biografija } : { kind: 'empty' };
  const city: CityView = work.loading ? { kind: 'loading' } : work.error ? { kind: 'error' }
    : work.data?.workAreas?.length ? { kind: 'city', city: workerAreasLabel(work.data.workAreas) } : { kind: 'none' };
  // One way onward at a time, and a fresh one on every visit.
  const going = useRef(false);
  useFocusEffect(useCallback(() => { going.current = false; }, []));
  const go = (action: () => void) => { if (going.current) return; going.current = true; action(); };
  const editWithAi = (part: 'identity' | 'area') => {
    if(!user?.id || dirty || editor.busy || editor.uncertain) return;
    const correction=rememberAiCorrection({accountId:user.id,accountRevision},`worker.${part}`);
    if(correction)go(()=>router.navigate({pathname:'/profil/razgovor',params:{aiCorrection:correction.token}}));
  };
  const profile = editor.data;
  return <SettingsScreen title="Lični podaci" onBack={leave.back} right={profile && nameSave ? <NameSaveButton control={nameSave} /> : undefined}>
    {profile ? <>
      <ProfilePhotoBlock ready={!dirty && !editor.busy}
        photo={<ProfilePhoto profileId={profile.profileId} size={EDIT_PHOTO} fallback={<Avatar initials={inicijali(profile.displayName)} size={EDIT_PHOTO} />} own />}
        onOpen={() => { if (!dirtyNow.current) go(() => router.push({ pathname: '/profil/fotografija', params: { profileId: profile.profileId } })); }} />
      <DisplayNameForm key={profile.revision} savedName={profile.displayName} busy={editor.busy} uncertain={editor.uncertain}
        onDirtyChange={value => { dirtyNow.current = value; setDirty(value); }} onSaveControl={setNameSave} saved={editor.saved} error={editor.error} checking={editor.busy || editor.loading} check={check}
        save={(name, requestId) => editor.save(async () => {
          const result = await requesterProfileClientService.save({ displayName: name, clientRequestId: requestId, expectedRevision: profile.revision });
          if (!result.ok) return result;
          void work.refresh();
          return { ok: true, podatak: result.podatak.identity };
        })} />
      {/* "O meni" is the work profile's text, written where the work profile is: its editor opens on that part. */}
      {dirty?<T variant="note" tone="muted">Sačuvajte ime pre izmene fotografije ili radnog profila.</T>:null}
      <ProfileFactRows about={about} city={city} onAbout={() => editWithAi('identity')} onCity={() => editWithAi('area')}
        disabled={dirty||editor.busy||editor.uncertain} />
      <VisibilityNote />
    </>
      : editor.error && !editor.loading ? <StateView kind="error" title="Profil nije učitan" body={editor.error}
        primary={{ label: 'Proverite sačuvane podatke', onPress: check, disabled: editor.busy || editor.loading }} />
        : <QuietReadState art="person" title="Učitavamo lične podatke…"
          body="Proveravamo sačuvano ime pre nego što omogućite izmene." />}
    {leave.sheet}
  </SettingsScreen>;
}
