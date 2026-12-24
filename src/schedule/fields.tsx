import { useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { clockText } from '@/account/logic'
import { Group } from '@/account/shared'
import { useAccount } from '@/auth/account'
import { useLocale, useT, type Translator } from '@/i18n'
import { useWakeAt } from '@/jobs/use-deadline'
import { formatDateTime, localDateTime } from '@/region'
import { Check, Chip, Field, LinkButton, Row, T } from '@/ui/controls'
import { Reveal } from '@/ui/loading'
import { Rule } from '@/ui/page'
import { DatePicker } from './calendar.tsx'
import { dayText } from './dates.ts'
import { inspectClock, moveStart, reminders, reminderStatus, type Clock, type Draft, type Reminder } from './draft.ts'
import type { Scheduled } from './models.ts'

function reminderText(minutes: Reminder, t: Translator) {
  switch (minutes) {
    case 0: return t('Na početku')
    case 15: return t('15 min ranije')
    case 60: return t('Sat ranije')
    case 1440: return t('24 sata ranije')
  }
}

function ClockField({ label, value, onChange, zone, disabled }: {
  label: string; value: Clock; onChange: (clock: Clock) => void; zone: string; disabled: boolean
}) {
  const t = useT()
  const { result, selected } = inspectClock(value, zone)
  return <View style={s.section}>
    <Field label={label} value={value.time} placeholder="00:00" maxLength={5}
      keyboardType="number-pad" editable={!disabled} onChangeText={raw => onChange({ date: value.date, time: clockText(raw) })}
      error={result.kind === 'gap' ? t('Ovo vreme ne postoji zbog pomeranja sata. Izaberite drugo vreme.')
        : result.kind === 'invalid' && value.time.length === 5 ? t('Upišite vreme od 00:00 do 23:59.') : undefined} />
    {result.kind === 'ambiguous' && <Reveal style={s.section}>
      <T tone="detail">{t('Sat se vraća. Izaberite koje vreme želite.')}</T>
      <View style={s.chips}>
        {result.choices.map(choice => <Chip key={choice.offset} label={'UTC' + choice.offset}
          selected={selected?.instant === choice.instant} disabled={disabled}
          onPress={() => onChange({ ...value, offset: choice.offset })} />)}
      </View>
    </Reveal>}
  </View>
}

function ReminderOptions({ item, draft, onChange, disabled }: Props) {
  const { account } = useAccount()
  const { language, t } = useLocale()
  const { selected } = inspectClock(draft.start, item.zone)
  const { reminder } = draft
  const active = reminder !== null
  const enabled = account.preferences.reminders
  const prior = item.entry
  const focused = useIsFocused()
  const now = Date.now()
  const options = reminders.map(minutes => ({
    minutes, status: selected && reminderStatus(selected.instant, minutes, prior?.remindAt, now),
  }))
  const current = options.find(option => option.minutes === reminder)?.status
  const processed = prior?.processedAt && current?.unchanged
  const available = options.some(option => !option.status?.expired)
  const next = Math.min(...options.map(({ minutes, status }) =>
    status && status.at > now && (active || minutes === 0) ? status.at : Infinity))
  useWakeAt(next, focused && enabled)
  function choose(minutes: Reminder | null) {
    if (disabled) return
    if (minutes !== null && (!enabled || (selected && reminderStatus(selected.instant, minutes).expired))) return
    onChange({ ...draft, reminder: minutes })
  }
  return <Group>
    <Check label={t('Podsetite me')} checked={active} disabled={disabled || (!active && (!enabled || !available))}
      onChange={yes => choose(yes ? 0 : null)} testID="schedule-remind" />
    {active && <Reveal style={s.section}>
      <View style={s.chips}>
        {options.map(({ minutes, status }) => <Chip key={minutes} selected={minutes === reminder} label={reminderText(minutes, t)}
          testID={'schedule-remind-' + minutes} onPress={() => choose(minutes)}
          disabled={disabled || !enabled || !!status?.expired} />)}
      </View>
      {current && <T tone="detail" muted>{formatDateTime(current.at, item.zone, language)}</T>}
      {processed && <T tone="detail" muted>{prior?.notifiedAt ? t('Podsetnik je poslat u aplikaciji.')
        : t('Podsetnik je preskočen.')}</T>}
    </Reveal>}
    {enabled && selected && !processed && (!available || (active && options.some(o => o.status?.expired))) &&
      <T tone="detail" muted accessibilityLiveRegion="polite">{current?.expired && !current.unchanged
        ? t('Vreme podsetnika je prošlo. Izaberite kasnije vreme.')
        : t('Prošli termini za podsetnik nisu dostupni.')}</T>}
    {!enabled && <View style={s.section}>
      <T tone="detail" muted>{t('Podsetnici su isključeni u podešavanjima.')}</T>
      <LinkButton label={t('Obaveštenja')} disabled={disabled} onPress={() => router.push('/podesavanja/obavestenja')} />
    </View>}
  </Group>
}

type Props = { item: Scheduled; draft: Draft; disabled: boolean; onChange: (next: Draft) => void }

export function EntryFields(props: Props) {
  const { item, draft, onChange, disabled } = props
  const { t, language } = useLocale()
  const [picker, setPicker] = useState<'start' | 'end'>()
  const { start, end, timed } = draft
  return <>
    <Group>
      <Row art="calendar" label={timed ? t('Datum početka') : t('Datum')} detail={dayText(start.date, language)} onPress={() => setPicker('start')}
        disabled={disabled} testID="schedule-date" />
      <Rule />
      <Check label={t('Dodajte vreme')} checked={timed} disabled={disabled} testID="schedule-time"
        onChange={yes => onChange({ ...draft, timed: yes, reminder: null })} />
      {timed && <Reveal style={s.section}>
        <ClockField label={t('Početak')} zone={item.zone} value={start} disabled={disabled}
          onChange={clock => onChange({ ...draft, start: clock })} />
        <Check label={t('Dodajte kraj')} checked={!!end} disabled={disabled} testID="schedule-with-end"
          onChange={yes => onChange({ ...draft, end: yes ? { date: start.date, time: '' } : null })} />
        {end && <Reveal>
          <Row art="calendar" label={t('Datum završetka')} detail={dayText(end.date, language)}
            onPress={() => setPicker('end')} disabled={disabled} testID="schedule-end-date" />
          <ClockField label={t('Kraj')} zone={item.zone} value={end} disabled={disabled}
            onChange={clock => onChange({ ...draft, end: clock })} />
        </Reveal>}
        <T muted tone="small">{t('Lokalno vreme')} · {item.zone}</T>
      </Reveal>}
    </Group>
    <Field label={t('Lična beleška')} multiline maxLength={1000} style={s.note} editable={!disabled}
      value={draft.note} testID="schedule-note" onChangeText={note => onChange({ ...draft, note })} />
    {timed && <ReminderOptions {...props} />}
    {picker && <DatePicker day={picker === 'end' && end ? end.date : start.date}
      title={picker === 'end' ? t('Datum završetka') : timed ? t('Datum početka') : undefined}
      today={localDateTime(Date.now(), item.zone).date} onClose={() => setPicker(undefined)}
      onChange={day => {
        setPicker(undefined)
        if (disabled) return
        onChange(picker === 'end' && end ? { ...draft, end: day === end.date ? end : { date: day, time: end.time } }
          : moveStart(draft, day))
      }} />}
  </>
}

const s = StyleSheet.create({
  chips: { flexDirection: 'row', flexWrap: 'wrap', gap: 7 },
  section: { gap: 8, paddingBottom: 10 },
  note: { minHeight: 96, textAlignVertical: 'top' },
})
