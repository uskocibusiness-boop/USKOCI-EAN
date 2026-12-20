import { memo, type ReactNode } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import { CheckIcon, StarIcon, XIcon } from 'phosphor-react-native'
import { useLocale, useT } from '@/i18n'
import { countText, timeAgo } from '@/i18n/quantities'
import { localeTags } from '@/region'
import { Art, type Subject } from '@/ui/art'
import { IconButton, T, Touch } from '@/ui/controls'
import { Rule } from '@/ui/page'
import { card, color } from '@/ui/theme'
import { Portrait } from '@/account/shared'
import type { Person } from '@/account/models'
import type { JobCardData, Price } from './models'
import { amountText, applyState, jobState, placeText, priceUnit, scheduleLabel } from './format'

export function Tag({ label, tone = 'green', tick }: {
  label: string; tone?: 'green' | 'gray' | 'amber' | 'red'; tick?: boolean
}) {
  const [backgroundColor, ink] = tone === 'amber' ? [color.warm,color.amber] :
    tone === 'red' ? [color.blush,color.danger] :
    tone === 'gray' ? [color.wash,color.secondary] : [color.tint,color.green]
  return <View style={[s.tag, { backgroundColor }]}>
    {tick && <CheckIcon color={ink} weight="bold" size={14} />}
    <T tone="label" style={{ flexShrink: 1 }} ink={ink}>{label}</T>
  </View>
}

export function Fact({ art, children, small = false }: { art: Subject; children: ReactNode; small?: boolean }) {
  return <View style={s.fact}>
    <Art name={art} size={small ? 22 : 26} />
    <View style={{ flex: 1 }}>{children}</View>
  </View>
}

export function PriceLine({ price, minimum, small, offersLabel, suffix, reserve }: {
  price: Price; minimum?: number; small?: boolean; offersLabel?: string; suffix?: ReactNode; reserve?: boolean
}) {
  const { language, t } = useLocale()
  const amount = price.amount == null ? offersLabel || t('Prikuplja ponude') : amountText(price,language,t,minimum)
  const basis = priceUnit(price.basis,t)
  return <Fact art="money" small={small}>
    <View style={[s.flex, reserve && { minHeight: 43, alignContent: 'center' }]}>
      <T tone={price.amount == null ? 'action' : 'price'} style={[{ flexShrink: 1 }, small && { fontSize: 17 }]}>{amount}</T>
      {basis ? <T tone={small ? 'small' : 'detail'} muted>{basis}</T> : null}
      {suffix}
    </View>
  </Fact>
}

export function PersonName({ person, detail, small, more, link }: {
  person: Person; detail?: string; small?: boolean; more?: ReactNode; link?: boolean
}) {
  const { language, t } = useLocale()
  const name = person.name || t('Bivši korisnik')
  const content = <>
    <Portrait name={name} avatarId={person.avatarId} size={small ? 34 : 42} />
    <View style={{ flex: 1, gap: 2 }}>
      <T tone={small ? 'detail' : 'body'} numberOfLines={link ? undefined : 1}>{name}</T>
      <View style={[s.flex,{ columnGap: 4 }]}>
        {person.rating != null ? <>
          <StarIcon weight="fill" size={14} color={color.ink} />
          <T tone="small">{person.rating.toLocaleString(localeTags[language],{ maximumFractionDigits: 2 })} ({person.reviews})</T>
        </> : <T tone="small" muted>{t('Još nema ocena')}</T>}
        {detail && <T tone="small" muted>· {detail}</T>}
      </View>
    </View>
    {more}
  </>
  if (link && person.name) return <Touch quiet style={s.person} onPress={() => router.push('/osoba/' + person.id)}>
    {content}
  </Touch>
  return <View style={s.person}>{content}</View>
}

export function Slots({ job }: { job: JobCardData }) {
  const t = useT()
  const n = job.people-job.free
  return <View style={s.slots} accessible accessibilityLabel={t('Popunjeno {n} od {total} mesta', { n, total: job.people })}>
    <Art name="people" size={21} />
    <T tone="detail">{n}/{job.people}</T>
  </View>
}

export function JobFacts({ job, compact, short, agreed, location, time, extra }: {
  job: JobCardData; compact?: boolean; short?: boolean; agreed?: Price; location?: string; time?: string; extra?: ReactNode
}) {
  const { language, t } = useLocale()
  const distance = job.meters == null || job.mode === 'REMOTE' ? '' : job.meters < 1000 ?
    t('manje od 1 km') : t('oko {n} km',{ n: Math.round(job.meters/1000) })
  const label = location ?? placeText(job,language,t)
  const date = time ?? scheduleLabel(job,language,t)
  return <View style={{ gap: compact ? 5 : 9 }}>
    <PriceLine price={agreed ?? job} small={compact} reserve={compact && !short}
      offersLabel={job.mine ? t('Tražite ponude') : t('Po dogovoru')} />
    <Fact art={job.mode === 'REMOTE' ? 'remote' : 'pin'} small={compact}>
      <T tone={compact ? 'detail' : 'body'} muted numberOfLines={compact ? 1 : undefined}>
        {label}{distance && ' · ' + distance}
      </T>
    </Fact>
    <Fact art="calendar" small={compact}>
      <T tone={compact ? 'detail' : 'body'} muted numberOfLines={compact ? 2 : undefined}>{date}</T>
      {extra}
    </Fact>
  </View>
}

export function JobFoot({ job, compact, own }: { job: JobCardData; compact?: boolean; own?: boolean }) {
  const { language,t } = useLocale()
  const people = <Slots job={job} />
  return job.mine ? <View style={[s.person, { minHeight: compact ? 43 : 45 }]}>
    <View style={{ flex: 1, gap: 4 }}>
      <T tone="detail" ink={job.pending ? color.green : color.secondary}>
        {job.state !== 'OPEN' ? jobState(job.state,t) :
          job.pending ? countText('application',job.pending,language) : t('Još nema prijava')}
      </T>
      {!own && <T tone="small" muted>{timeAgo(job.publishedAt,language,job.zone)}</T>}
    </View>
    {people}
  </View> : <PersonName person={job.owner} small={compact} more={people}
    detail={compact ? undefined : timeAgo(job.publishedAt,language,job.zone)} />
}

export const JobCard = memo(function JobCard({ job, selected, compact, own, onPress, onDismiss }: {
  job: JobCardData; selected?: boolean; compact?: boolean; own?: boolean; onPress?: () => void; onDismiss?: () => void
}) {
  const t = useT()
  const { fontScale } = useWindowDimensions()
  const open = onPress ?? (() => router.push('/zadatak/' + job.id))
  const fixed = compact && !selected && fontScale <= 1.2
  return <View style={[card, compact && !selected && { flexGrow: 1 }, selected && s.selected]}>
    <Touch onPress={open} style={[s.body, compact && { gap: 10, padding: 15 }]} testID={'task-' + job.id}>
      <View style={{ gap: 7, paddingRight: onDismiss ? 38 : 0 }}>
        {own ? <Tag label={jobState(job.state,t)} tone={job.state === 'OPEN' ? 'green' : 'gray'} /> :
          job.mine ? <Tag label={t('Moj oglas')} /> :
          job.applied ? <Tag label={applyState(job.applied,t)} tick={job.applied === 'SELECTED'} /> : null}
        <T tone="card" numberOfLines={compact && fontScale <= 1.4 ? 2 : 3}
          style={fixed ? { minHeight: Math.ceil(50*fontScale) } : undefined}>{job.title}</T>
      </View>
      <JobFacts job={job} compact={compact} short={selected} />
      {!selected && <View style={{ gap: 10, marginTop: 'auto' }}>
        <Rule />
        <JobFoot job={job} compact={compact} own={own} />
      </View>}
    </Touch>
    {onDismiss && <IconButton onPress={onDismiss} label={t('Zatvorite')} icon={XIcon} plain
      style={{ position: 'absolute', right: 4, top: 4 }} />}
  </View>
})

const s = StyleSheet.create({
  body: { padding: 18, gap: 14, flexGrow: 1 },
  selected: { borderColor: color.green, boxShadow: '0px 5px 20px rgba(18,55,36,.15)' },
  fact: { flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 24 },
  flex: { flexDirection: 'row', flexWrap: 'wrap', alignItems: 'baseline', columnGap: 7 },
  person: { flexDirection: 'row', alignItems: 'center', gap: 11, minHeight: 45 },
  slots: { flexDirection: 'row', alignItems: 'center', gap: 5 },
  tag: { alignSelf: 'flex-start', flexDirection: 'row', alignItems: 'center', gap: 5,
    paddingHorizontal: 10, paddingVertical: 4, borderRadius: 9, maxWidth: '100%' },
})
