import { useCallback, useRef, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { router, useFocusEffect, useIsFocused } from 'expo-router'
import { DeviceMobileIcon, DevicesIcon } from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { backend, signOut } from '@/data/client'
import { explain } from '@/data/errors'
import { useRead } from '@/data/requests'
import { useLocale, useT } from '@/i18n'
import { formatDateTime, markets } from '@/region'
import { Button, Field, LinkButton, Notice, T } from '@/ui/controls'
import { Empty, Rule, Screen, Sheet } from '@/ui/page'
import { ListLoading } from '@/ui/loading'
import { color } from '@/ui/theme'
import type { AccountSession } from './models.ts'
import { back, Group, Retry, useVisit } from './shared.tsx'

export function SessionsScreen() {
  const { t, language } = useLocale()
  const { account } = useAccount()
  const focused = useIsFocused()
  const sessions = useRead<AccountSession[]>('account.sessions', {}, focused, 0)
  const locked = useRef(false)
  const [confirm, setConfirm] = useState(false)
  const [pending, wait] = useState(false)
  const [error, fail] = useState<unknown>()
  const [done, finish] = useState(false)
  const date = (instant: string) => formatDateTime(instant, markets[account.profile.market].timeZone, language)
  const others = sessions.data?.some(item => !item.current)
  async function endOthers() {
    if (locked.current) return
    locked.current = true
    wait(true)
    fail(undefined)
    try {
      await signOut('others')
      setConfirm(false)
      finish(true)
      await sessions.refetch()
    } catch (e) { fail(e) }
    finally { locked.current = false; wait(false) }
  }
  return <Screen title={t('Aktivne sesije')} onBack={back} wash testID="sessions">
    {sessions.isError ? <Retry error={sessions.error} reload={() => void sessions.refetch()} /> :
      sessions.isPending ? <ListLoading variant="messages" count={2} /> : <>
        <Group>
          {sessions.data.map(({ current, startedAt, lastSeen }, index) => {
            const Icon = current ? DeviceMobileIcon : DevicesIcon
            return <View key={startedAt + '-' + index}>
              {index > 0 && <Rule />}
              <View style={s.session}>
                <Icon size={25} color={current ? color.green : color.secondary} />
                <View style={s.description}>
                  <T tone="action">{current ? t('Ova sesija') : t('Druga sesija')}</T>
                  <T tone="small" muted>{t('Početak sesije')} · {date(startedAt)}</T>
                  <T tone="small" muted>{t('Poslednja obnova')} · {date(lastSeen)}</T>
                </View>
              </View>
            </View>
          })}
        </Group>
        {others ? <Button variant="secondary" label={t('Završite ostale sesije')}
          onPress={() => setConfirm(true)} disabled={pending} testID="sessions-others" /> :
          <Notice kind="info" text={done ? t('Ostale sesije su završene.') : t('Nema drugih aktivnih sesija.')} />}
        <T muted tone="detail">{t('Poslednja obnova pokazuje kada je aplikacija obnovila pristup nalogu.')}</T>
      </>}
    <Sheet visible={confirm} title={t('Završite ostale sesije')}
      onClose={() => { if (!pending) { setConfirm(false); fail(undefined) } }}>
      <T>{t('Ostaćete prijavljeni ovde. Na drugim uređajima pristup može kratko ostati aktivan.')}</T>
      <Notice text={explain(t, error)} />
      <Button label={t('Završite ostale sesije')} variant="destructive"
        onPress={endOthers} loading={pending} testID="sessions-confirm" />
    </Sheet>
  </Screen>
}

export function PasswordScreen() {
  const t = useT()
  const { account } = useAccount()
  const visit = useVisit()
  const [before, setBefore] = useState('')
  const [after, setAfter] = useState('')
  const [error, fail] = useState<string>()
  const [done, finish] = useState<'changed' | 'review'>()
  const [pending, wait] = useState(false)
  const locked = useRef(false)
  const clear = useCallback(() => { setBefore(''); setAfter(''); fail(undefined) }, [])
  useFocusEffect(useCallback(() => clear, [clear]))

  async function save() {
    if (locked.current) return
    if (!before) { fail(t('Upišite trenutnu lozinku.')); return }
    if (Array.from(after).length < 10) { fail(t('Lozinka mora imati najmanje 10 znakova.')); return }
    if (after === before) { fail(t('Nova lozinka mora se razlikovati od prethodne.')); return }
    const current = visit()
    locked.current = true
    wait(true)
    fail(undefined)
    let changed = false
    try {
      // Send credentials directly to Auth. They never enter the command retry cache or route state.
      const { error } = await backend().auth.updateUser({ current_password: before, password: after })
      if (error) {
        if (current()) {
          if (error.code === 'current_password_invalid' || error.code === 'current_password_required') {
            setBefore('')
            fail(t('Proverite trenutnu lozinku.'))
          } else fail(explain(t, error))
        }
        return
      }
      changed = true
      clear()
      const latest = await backend().auth.getSession()
      if (latest.error || latest.data.session?.user.id !== account.userId) { finish('review'); return }
      await signOut('others')
      finish('changed')
    } catch (e) {
      if (changed) finish('review')
      else if (current()) fail(explain(t, e))
    } finally { locked.current = false; wait(false) }
  }
  return <Screen title={t('Promenite lozinku')} onBack={back} keyboard testID="change-password"
    footer={!done ? <>
      <Notice text={error} />
      <Button label={t('Sačuvajte lozinku')} onPress={save} loading={pending} testID="password-save" />
    </> : undefined}>
    {done ? <Empty title={t('Lozinka je promenjena.')}
      detail={done === 'review' ? t('Proverite i završite ostale sesije.') : t('Ostale sesije su završene.')}
      action={done === 'review' ? t('Aktivne sesije') : t('Nazad')}
      onPress={done === 'review' ? () => router.replace('/podesavanja/pristup') : back} /> : <>
      <Field secret label={t('Trenutna lozinka')} autoComplete="current-password" testID="password-current"
        value={before} onChangeText={value => { setBefore(value); fail(undefined) }}
        autoCapitalize="none" autoCorrect={false} editable={!pending} />
      <Field secret label={t('Nova lozinka')} autoComplete="new-password" testID="password-new"
        hint={t('Najmanje 10 znakova.')} value={after} onChangeText={value => { setAfter(value); fail(undefined) }}
        autoCapitalize="none" autoCorrect={false} editable={!pending} onSubmitEditing={save} />
      <T muted tone="detail">{t('Posle promene lozinke završićemo ostale sesije.')}</T>
      <LinkButton label={t('Aktivne sesije')} onPress={() => router.push('/podesavanja/pristup')} disabled={pending} />
    </>}
  </Screen>
}

const s = StyleSheet.create({
  session: { flexDirection: 'row', alignItems: 'flex-start', gap: 12, paddingVertical: 15 },
  description: { flex: 1, gap: 5 },
})
