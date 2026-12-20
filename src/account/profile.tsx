import { useState } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { router, useIsFocused, useLocalSearchParams } from 'expo-router'
import {
  CalendarBlankIcon, CameraIcon, ChatCircleDotsIcon, DotsThreeIcon, FlagIcon, GearSixIcon,
  ListChecksIcon, PaperPlaneTiltIcon, PencilSimpleIcon, ProhibitIcon, StarIcon,
} from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { explain } from '@/data/errors'
import { useRead } from '@/data/requests'
import { useLocale, useT } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { localeTags } from '@/region'
import { Button, IconButton, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Empty, Rule, Screen, Sheet } from '@/ui/page'
import { ListLoading } from '@/ui/loading'
import { color } from '@/ui/theme'
import { accountId, visibleWork } from './logic.ts'
import type { PersonView } from './models.ts'
import { back, Group, Portrait, Retry, Section, useContactChange } from './shared.tsx'
import { useWorkDrafts, WorkDetails } from './work.tsx'

function photo() { router.push('/profil/fotografija') }
function ratings(id: string) { router.push('/ocene/' + encodeURIComponent(id)) }

function Stats({ data, personal }: { data: PersonView; personal?: boolean }) {
  const { t, language } = useLocale()
  const { width, fontScale } = useWindowDimensions()
  const { person } = data
  const wrap = width / Math.max(1, fontScale) < 330
  const completed = <>
    <T tone="title">{data.completed ?? '—'}</T>
    <T tone="small" muted>{t('Završeni dogovori')}</T>
  </>
  return <View style={[s.stats, wrap && s.column]}>
    <Touch style={[s.stat, !wrap && s.stretch]} accessibilityRole="link" onPress={() => ratings(person.id)}>
      {person.rating !== null && <View style={s.rating}>
        <StarIcon size={19} weight="fill" color={color.orange} />
        <T tone="title">{person.rating.toLocaleString(localeTags[language], { maximumFractionDigits: 2 })}</T>
      </View>}
      <T tone={person.reviews ? 'small' : 'detail'} muted={!!person.reviews}>
        {person.reviews ? countText('review', person.reviews, language) : t('Još nema ocena')}
      </T>
    </Touch>
    {wrap ? <Rule /> : <View style={s.divider} />}
    {personal ? <Touch style={[s.stat, !wrap && s.stretch]} accessibilityRole="link"
      onPress={() => router.push('/(tabs)/dogovori?view=previous')}>{completed}</Touch> :
      <View style={[s.stat, !wrap && s.stretch]}>{completed}</View>}
  </View>
}

export function ProfileScreen() {
  const t = useT()
  const { account } = useAccount()
  const focused = useIsFocused()
  const detail = useRead<PersonView>('work.person', { userId: account.userId }, focused, 0)
  const drafts = useWorkDrafts(focused)
  const { name, avatarId } = account.profile
  const { width, fontScale } = useWindowDimensions()
  const stack = width / Math.max(1, fontScale) < 285
  const data = detail.isError || detail.data?.person.id !== account.userId ? undefined : detail.data
  const work = data?.work
  const status = work ? (work.active ? t('Aktivan profil') : t('Profil je na pauzi')) :
    drafts.data?.length ? t('Nacrt') : undefined
  return <Screen title={t('Moj profil')} onBack={back} wash testID="my-profile"
    end={<IconButton label={t('Izmenite lične podatke')} icon={PencilSimpleIcon} testID="profile-edit"
      onPress={() => router.push('/profil/podaci')} />}>
    <View style={[s.intro, stack && s.column]}>
      <Touch onPress={photo} accessibilityLabel={t('Fotografija profila')} testID="profile-photo">
        <Portrait name={name} avatarId={avatarId} />
        <View style={s.camera}><CameraIcon size={16} color={color.paper} weight="bold" /></View>
      </Touch>
      <T tone="title" style={stack ? s.stacked : s.stretch}>{name}</T>
    </View>
    {detail.isError ? <Retry error={detail.error} reload={() => void detail.refetch()} /> :
      data ? <Stats data={data} personal /> : <ListLoading variant="messages" count={1} />}
    <LinkButton label={t('Pogledajte javni profil')} testID="profile-preview"
      onPress={() => router.push('/osoba/' + account.userId)} />
    <Group>
      <Row art="tool" label={t('Radni profil')} detail={status} onPress={() => router.push('/radni-profil')} />
    </Group>
    <Section title={t('Moje aktivnosti')}>
      <Row icon={ListChecksIcon} label={t('Moji zadaci')} onPress={() => router.push('/moji-zadaci')} />
      <Row icon={PaperPlaneTiltIcon} label={t('Moje prijave')} onPress={() => router.push('/moje-prijave')} />
      <Row icon={CalendarBlankIcon} label={t('Moj raspored')} onPress={() => router.push('/raspored')} />
      <Rule />
      <Row art="money" label={t('Moja zarada')} testID="my-earnings" onPress={() => router.push('/zarada')} />
    </Section>
    <Group>
      <Row icon={ChatCircleDotsIcon} label={t('AI razgovori')} onPress={() => router.push('/nacrti')} />
      <Row icon={GearSixIcon} label={t('Podešavanja')} onPress={() => router.push('/podesavanja')} />
    </Group>
  </Screen>
}

export function PersonScreen() {
  const { id } = useLocalSearchParams<{ id?: string }>()
  const target = accountId(id)
  const t = useT()
  if (!target) return <Screen onBack={back} title={t('Javni profil')}>
    <Empty title={t('Ovaj sadržaj više nije dostupan.')} />
  </Screen>
  return <PublicProfile key={target} target={target} />
}

function PublicProfile({ target }: { target: string }) {
  const t = useT()
  const { account } = useAccount()
  const own = account.userId === target
  const { width, fontScale } = useWindowDimensions()
  const stack = width / Math.max(1, fontScale) < 285
  const focused = useIsFocused()
  const result = useRead<PersonView>('work.person', { userId: target }, focused, 0)
  const action = useContactChange()
  const [mode, show] = useState<'menu' | 'block' | 'blocked' | null>(null)
  const data = result.isError || result.data?.person?.id !== target ? undefined : result.data
  const person = data?.person
  const work = visibleWork(data?.work ?? null)
  const comments = data?.ratings.filter(review => review.comment?.trim()).slice(0, 3) ?? []
  const block = async () => {
    if (await action.save('account.block', target)) show('blocked')
  }
  return <Screen onBack={back} title={t('Javni profil')} wash testID="public-profile"
    end={!own && !!person && mode !== 'blocked' ? <IconButton label={t('Opcije profila')}
      icon={DotsThreeIcon} onPress={() => show('menu')} testID="public-profile-actions" /> : undefined}>
    {mode === 'blocked' ? <Empty title={t('Osoba je blokirana.')} action={t('Nazad')} onPress={back} /> :
      result.isPending ? <ListLoading variant="messages" count={1} /> :
      !data || !person?.name ? <Retry error={result.error} reload={() => void result.refetch()} /> : <>
        <View style={[s.intro, stack && s.column]}>
          <Portrait name={person.name} avatarId={person.avatarId} />
          <T tone="title" style={stack ? s.stacked : s.stretch}>{person.name}</T>
        </View>
        <Stats data={data} />
        {own && <T muted tone="detail">{t('Ovako vas vide drugi korisnici.')}</T>}
        {work && <WorkDetails work={work} />}
        <Section title={t('Komentari')}>
          {comments.length ? comments.map(review => <View key={review.id} style={s.comment}>
            <View style={s.rating}>
              <T tone="action" style={s.stretch}>{review.author?.name || t('Korisnik')}</T>
              <StarIcon size={17} color={color.orange} weight="fill" />
              <T tone="action">{review.score}</T>
            </View>
            <T tone="small" muted>{review.asWorker ? t('Za obavljen posao') : t('Za objavljeni zadatak')}</T>
            <T selectable>{review.comment}</T>
          </View>) : <T muted style={s.comment}>{t('Nema komentara za prikaz.')}</T>}
          {!!person.reviews && <LinkButton label={t('Sve ocene')} onPress={() => ratings(person.id)} />}
        </Section>
      </>}
    {!own && <Sheet visible={mode === 'menu' || mode === 'block'} title={mode === 'block' ?
      t('Blokirajte osobu') : t('Opcije profila')} onClose={() => { if (!action.pending) { show(null); action.clear() } }}>
      {mode === 'menu' ? <View>
        <Row icon={FlagIcon} label={t('Prijavite profil ili fotografiju')} onPress={() => {
          show(null)
          router.push('/podrska?personId=' + target)
        }} />
        <Row icon={ProhibitIcon} label={t('Blokirajte osobu')} danger onPress={() => show('block')} />
      </View> : <>
        <T>{t('Ova osoba više neće moći da vam šalje nove poruke i prijave.')}</T>
        <T muted>{t('Ako imate dogovor u toku, možete se obratiti podršci.')}</T>
        <Notice text={explain(t, action.error)} />
        <Button variant="destructive" label={t('Blokirajte osobu')} onPress={block} loading={action.pending}
          testID="block-confirm" />
      </>}
    </Sheet>}
  </Screen>
}

const s = StyleSheet.create({
  intro: { flexDirection: 'row', alignItems: 'center', gap: 17, paddingVertical: 9 },
  stretch: { flex: 1 },
  stacked: { textAlign: 'center', maxWidth: '100%' },
  column: { flexDirection: 'column', gap: 8 },
  camera: {
    position: 'absolute', bottom: -1, right: -2, width: 27, height: 27, borderRadius: 14,
    backgroundColor: color.green, borderWidth: 2, borderColor: color.paper, alignItems: 'center', justifyContent: 'center',
  },
  stats: { flexDirection: 'row', alignItems: 'stretch', gap: 16, paddingVertical: 4 },
  stat: { minHeight: 54, alignItems: 'center', justifyContent: 'center', gap: 3 },
  divider: { backgroundColor: color.line, width: StyleSheet.hairlineWidth },
  rating: { flexDirection: 'row', alignItems: 'center', gap: 6 },
  comment: { paddingVertical: 14, gap: 6 },
})
