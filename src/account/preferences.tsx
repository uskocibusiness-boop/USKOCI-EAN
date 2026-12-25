import { useState } from 'react'
import { Switch, View, useWindowDimensions } from 'react-native'
import { DeviceAlerts } from '@/alerts/device'
import { useAccount } from '@/auth/account'
import { explain } from '@/data/errors'
import type { Preferences } from '@/data/models'
import { useLocale } from '@/i18n'
import { marketName } from '@/region'
import { Button, Field, Notice, Row, T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import { Rule, Screen } from '@/ui/page'
import { clockText, samePreferences, validPreferences } from './logic.ts'
import { back, Section, useProfileChange, useVisit } from './shared.tsx'

type Edit = { initial: Preferences; values: Preferences }

// One focus stop and one press handler for the entire setting.
function PreferenceRow({ label, hint, checked, disabled, onChange, testID }: {
  label: string; hint?: string; checked: boolean; disabled: boolean; onChange: (value: boolean) => void; testID: string
}) {
  return <Touch quiet testID={testID} accessibilityRole="switch" accessibilityLabel={label}
    accessibilityHint={hint} accessibilityState={{ checked }} disabled={disabled} onPress={() => onChange(!checked)}>
    <Row label={label} trailing={
      <View pointerEvents="none" accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
        <Switch value={checked} disabled={disabled} accessible={false} focusable={false}
          trackColor={{ false: color.strongLine, true: color.green }} thumbColor={color.paper}
          ios_backgroundColor={color.strongLine} />
      </View>
    } />
  </Touch>
}

export function PreferencesScreen() {
  const { account } = useAccount()
  const { width, fontScale } = useWindowDimensions()
  const narrow = (Math.min(width, 720) - 88) / 2 < 34 + 55 * fontScale
  const { t, language } = useLocale()
  const action = useProfileChange()
  const visit = useVisit()
  const [draft, edit] = useState<Edit>()
  const values = draft?.values ?? account.preferences
  const changed = !samePreferences(values, account.preferences)
  const conflict = action.stale || (!!draft && !action.pending && !samePreferences(draft.initial, account.preferences)
    && changed)
  const locked = action.pending || conflict
  const showFooter = changed || locked || !!action.error
  const quiet = values.quietFrom !== null
  const valid = validPreferences(values)
  const categories = [
    ['messages', t('Poruke, podrška i nalog')],
    ['tasks', t('Preporuke zadataka')],
    ['agreements', t('Pitanja, prijave i dogovori')],
    ['reminders', t('Podsetnici')],
  ] as const

  function change(fields: Partial<Preferences>) {
    action.clear()
    const next = { ...values, ...fields }
    edit(samePreferences(next, account.preferences) ? undefined :
      { initial: draft?.initial ?? account.preferences, values: next })
  }
  async function save() {
    if (!valid || locked || !draft || !changed) return
    const current = visit()
    if (await action.save('account.preferences', values) && current()) back()
  }
  return <Screen title={t('Obaveštenja')} wash onBack={back} keyboard testID="notification-preferences"
    footer={showFooter && <>
      <Notice text={conflict ? t('Podaci su se promenili. Osvežite prikaz pre potvrde.') : explain(t, action.error)} />
      {conflict ? <Button variant="secondary" label={t('Učitajte sačuvane podatke')} loading={action.pending}
        onPress={async () => { if (await action.reload()) edit(undefined) }} /> :
        <Button label={t('Sačuvajte izmene')} onPress={save} loading={action.pending} testID="preferences-save"
          disabled={!valid || !changed} />}
    </>}>
    <Section title={t('Nalog')}>
      {categories.map(([key, label], index) => <View key={key}>
        {index > 0 && <Rule />}
        <PreferenceRow checked={values[key]} label={label} onChange={value => change({ [key]: value })}
          disabled={locked} testID={'preference-' + key} />
      </View>)}
      <Rule />
      <PreferenceRow checked={quiet} label={t('Tihi period')} hint={t('Pauzirajte slanje u određeno vreme')}
        testID="preferences-quiet" disabled={locked} onChange={enabled => change({
          quietFrom: enabled ? '22:00' : null, quietUntil: enabled ? '07:00' : null,
        })} />
      {quiet && <View style={{ gap: 10, paddingBottom: 11 }}>
        <View style={{ flexDirection: narrow ? 'column' : 'row', gap: 14 }}>
          <View style={narrow ? undefined : { flex: 1 }}>
            <Field label={t('Od')} value={values.quietFrom ?? ''} maxLength={5} keyboardType="number-pad"
              testID="preferences-from" onChangeText={text => change({ quietFrom: clockText(text) })}
              placeholder="22:00" editable={!locked} />
          </View>
          <View style={narrow ? undefined : { flex: 1 }}>
            <Field label={t('Do')} value={values.quietUntil ?? ''} maxLength={5} keyboardType="number-pad"
              testID="preferences-until" onChangeText={text => change({ quietUntil: clockText(text) })}
              placeholder="07:00" editable={!locked} />
          </View>
        </View>
        <T muted tone="small">{t('Lokalno vreme')} · {marketName(account.profile.market, language)}</T>
        {!valid && <Notice text={t('Upišite dva različita vremena od 00:00 do 23:59.')} />}
      </View>}
    </Section>
    <DeviceAlerts />
  </Screen>
}
