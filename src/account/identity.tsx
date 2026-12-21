import { useEffect, useRef, useState } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import { BriefcaseIcon, CameraIcon } from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { explain } from '@/data/errors'
import { useT } from '@/i18n'
import { discardMedia, MediaPhoto, PhotoButton } from '@/media'
import { blocked, canAttach, photoStep } from '@/media/photo-decisions'
import { PhotoNotice, useRetryTime } from '@/media/photo-notice'
import { usePhotoCheck } from '@/media/use-photo-check'
import { Button, Check, Field, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Screen, Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { displayName } from './logic.ts'
import { back, Portrait, useProfileChange, useVisit } from './shared.tsx'

export function PersonalScreen() {
  const t = useT()
  const { account: { profile } } = useAccount()
  const action = useProfileChange()
  const visit = useVisit()
  const [original, setOriginal] = useState(profile.name)
  const [text, setText] = useState(original)
  const [invalid, setInvalid] = useState(false)
  const name = displayName(text)
  const conflict = action.stale || (original !== profile.name && name !== profile.name && !action.pending)
  const photo = () => router.push('/profil/fotografija')
  async function load() {
    const refreshed = await action.reload()
    if (refreshed) {
      setText(refreshed.profile.name)
      setOriginal(refreshed.profile.name)
      setInvalid(false)
    }
  }
  async function save() {
    if (!name) { setInvalid(true); return }
    const current = visit()
    if (await action.save('account.rename', { name }) && current()) back()
  }
  return <Screen title={t('Lični podaci')} onBack={back} keyboard testID="personal-details"
    footer={<>
      <Notice text={conflict ? t('Podaci su se promenili. Osvežite prikaz pre potvrde.') : explain(t, action.error)} />
      {conflict ? <Button variant="secondary" label={t('Učitajte sačuvane podatke')} onPress={load} loading={action.pending} /> :
        <Button label={t('Sačuvajte izmene')} onPress={save} loading={action.pending}
          disabled={name === profile.name} testID="profile-save" />}
    </>}>
    <Touch style={s.avatar} accessibilityLabel={t('Fotografija profila')} onPress={photo} disabled={action.pending}>
      <Portrait name={profile.name} avatarId={profile.avatarId} size={106} />
      <View style={s.camera}><CameraIcon size={20} weight="bold" color={color.paper} /></View>
    </Touch>
    <Field label={t('Ime za prikaz')} value={text} testID="profile-name" maxLength={60}
      autoComplete="nickname" hint={t('Ovako vas vide drugi korisnici.')} editable={!action.pending}
      error={invalid ? t('Upišite ime od 2 do 60 znakova, bez brojeva i adrese.') : undefined}
      onChangeText={value => { setText(value); setInvalid(false); action.clear() }} />
    <Row icon={BriefcaseIcon} label={t('Radni profil')} detail={t('O meni, usluge i područje rada')}
      onPress={() => router.push('/radni-profil')} disabled={action.pending} />
  </Screen>
}

function discard(id: string | null) {
  if (id) void discardMedia(id).catch(() => {})
}

export function PhotoScreen() {
  const { account: { profile } } = useAccount()
  const t = useT()
  const action = useProfileChange()
  const visit = useVisit()
  const { width } = useWindowDimensions()
  const size = Math.min(232, Math.round(width * .55))
  const [pendingId, preview] = useState<string | null>(null)
  const [confirmedId, setOriginal] = useState(profile.avatarId)
  const [consent, agree] = useState(false)
  const [picking, setPicking] = useState(false)
  const checks = usePhotoCheck(pendingId ? [pendingId] : [], undefined, false)
  const value = pendingId ? checks.known[pendingId] : undefined
  const step = photoStep(value, Date.now())
  const delay = useRetryTime(step === 'wait' ? value?.next ?? 0 : 0)
  const busy = checks.busy || action.pending || picking
  const needsConsent = step === 'review' || step === 'wait'
  const [removing, remove] = useState(false)
  const draft = useRef<string | null>(null)
  const committing = useRef(false)
  const mounted = useRef(false)
  const conflict = action.stale || (!action.pending && profile.avatarId !== confirmedId)
  useEffect(() => {
    mounted.current = true
    return () => {
      mounted.current = false
      if (!committing.current) discard(draft.current)
    }
  }, [])
  function select(id: string | null) {
    if (!mounted.current || committing.current) { discard(id); return }
    if (draft.current !== id) discard(draft.current)
    draft.current = id
    checks.reset()
    agree(false)
    preview(id)
    action.clear()
  }
  async function save(mediaId: string | null) {
    if (committing.current || conflict || busy) return
    if (mediaId && (draft.current !== mediaId || step === 'blocked' || step === 'wait' || (needsConsent && !consent))) return
    const current = visit()
    committing.current = true
    try {
      if (mediaId) {
        const verified = step === 'ready' ? checks.known : await checks.check([mediaId], step === 'review' && consent)
        agree(false)
        if (step === 'status' || !current() || draft.current !== mediaId || !canAttach(verified?.[mediaId]?.result)) return
      }
      const saved = await action.save('media.avatar', { mediaId })
      if (!saved) return
      draft.current = null
      preview(null)
      remove(false)
      setOriginal(mediaId)
      if (current()) back()
    } finally {
      committing.current = false
      if (!mounted.current) discard(draft.current)
    }
  }
  async function refresh() {
    const next = await action.reload()
    if (next) {
      setOriginal(next.profile.avatarId)
      select(null)
      remove(false)
    }
  }
  const feedback = <>
    <Notice text={conflict ? t('Podaci su se promenili. Osvežite prikaz pre potvrde.') : explain(t, action.error)} />
    {conflict && <Button variant="secondary" label={t('Učitajte sačuvane podatke')}
      onPress={refresh} loading={action.pending} />}
  </>
  return <Screen title={t('Fotografija profila')} onBack={back} testID="profile-picture"
    footer={pendingId && !conflict && !blocked(value?.result) ?
      <Button label={step === 'ready' ? t('Postavite fotografiju') : step === 'status' ? t('Proverite ishod') : t('Proverite i postavite')}
        loading={busy} disabled={step === 'wait' || (needsConsent && !consent)}
        onPress={() => void save(pendingId)} testID="avatar-save" /> : undefined}>
    <View style={s.preview}>
      {pendingId ? <MediaPhoto mediaId={pendingId} label={t('Nova fotografija')}
        style={{ width: size, height: size, borderRadius: size / 2 }} /> :
        <Portrait name={profile.name} avatarId={profile.avatarId} size={size} />}
      <T muted tone="detail" style={s.center}>{t('Fotografiju mogu videti drugi korisnici.')}</T>
    </View>
    {pendingId && !conflict && <>
      <PhotoNotice value={value} />
      {needsConsent && !busy && <>
        <T tone="detail" muted>{t('Pre postavljanja šaljemo ovu fotografiju servisu Google Gemini da proveri da li je prikladna za profil.')}</T>
        <Check label={t('Dozvoljavam proveru')} checked={consent} onChange={agree} testID="avatar-consent"/>
      </>}
      {delay > 0 && <T muted tone="detail">{t('Pokušajte ponovo za {n} s.', { n:delay })}</T>}
      {checks.failure && <Notice kind="warning" text={t('Provera fotografije nije završena. Pokušajte ponovo.')} />}
    </>}
    {!removing && feedback}
    {!conflict && !removing && (pendingId ? <LinkButton label={t('Odustanite od izmene')} disabled={busy}
      style={s.middle} onPress={() => select(null)} /> : <>
      <PhotoButton kind="AVATAR" label={t('Izaberite fotografiju')} onReady={select} onBusyChange={setPicking}
        disabled={busy || removing} />
      {!!profile.avatarId && <LinkButton label={t('Uklonite fotografiju')} danger style={s.middle}
        onPress={() => { action.clear(); remove(true) }} disabled={busy} />}
    </>)}
    <Sheet title={t('Uklonite fotografiju')} visible={removing} onClose={() => {
      if (!action.pending) { action.clear(); remove(false) }
    }}>
      <T>{t('Na profilu će se umesto fotografije prikazivati inicijali.')}</T>
      {feedback}
      {!conflict && <Button variant="destructive" label={t('Uklonite fotografiju')} loading={action.pending}
        onPress={() => void save(null)} testID="avatar-remove" />}
    </Sheet>
  </Screen>
}

const s = StyleSheet.create({
  middle: { alignSelf: 'center' },
  center: { textAlign: 'center' },
  avatar: { alignSelf: 'center', marginTop: 6, marginBottom: 12 },
  preview: { alignItems: 'center', paddingVertical: 24, gap: 22 },
  camera: {
    position: 'absolute', bottom: 0, right: 0, width: 36, height: 36, borderRadius: 18,
    backgroundColor: color.green, borderWidth: 2, borderColor: color.paper, alignItems: 'center', justifyContent: 'center',
  },
})
