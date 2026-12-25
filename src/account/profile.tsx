import { useState } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { router, useIsFocused, useLocalSearchParams } from 'expo-router'
import {
  CameraIcon, DotsThreeIcon, FlagIcon, GearSixIcon,
  PencilSimpleIcon, ProhibitIcon, StarIcon, CalendarBlankIcon, ListChecksIcon, BriefcaseIcon,
  PaperPlaneTiltIcon, WalletIcon, ChatCircleIcon,
} from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { explain } from '@/data/errors'
import { useRead } from '@/data/requests'
import { useLocale, useT } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { localeTags } from '@/region'
import { IconButton, LinkButton, Row, T, Touch } from '@/ui/controls'
import { Empty, Rule, Screen, Sheet } from '@/ui/page'
import { ListLoading } from '@/ui/loading'
import { Art } from '@/ui/art'
import { color } from '@/ui/theme'
import { accountId, visibleWork } from './logic.ts'
import type { PersonView } from './models.ts'
import { back, Portrait, Retry, Section, useContactChange } from './shared.tsx'
import { PersonDialog } from './person-dialog'
import { useWorkDrafts } from './work.tsx'
import { WorkGallery } from './work-photos'
import { editableDraft } from './worker.ts'

function photo() { router.push('/profil/fotografija') }
function ratings(id: string) { router.push('/ocene/' + encodeURIComponent(id)) }

function Stats({ data, personal }: { data: PersonView; personal?: boolean }) {
  const { t, language } = useLocale()
  const { width, fontScale } = useWindowDimensions()
  const { person } = data
  const wrap = width / Math.max(1, fontScale) < 330
  const completed = <>
    <T tone="section">{data.completed ?? '—'}</T>
    <T tone="small" muted style={s.center}>{t('Završeni dogovori')}</T>
  </>
  return <View style={[s.stats, wrap && s.column]}>
    <Touch style={[s.stat, !wrap && s.stretch]} accessibilityRole="link" onPress={() => ratings(person.id)}>
      <View style={s.rating}>
        {person.rating == null ? <StarIcon size={20} color={color.secondary} /> : <Art name="rating" size={20} />}
        <T tone="section">{person.rating?.toLocaleString(localeTags[language], { maximumFractionDigits: 2 }) ?? '—'}</T>
      </View>
      <T tone="small" muted style={s.center}>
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
  const detail = useRead<PersonView>('work.person', { userId: account.userId }, focused, 15_000)
  const drafts = useWorkDrafts(focused)
  const { name, avatarId } = account.profile
  const { width, fontScale } = useWindowDimensions()
  const stack = width / Math.max(1, fontScale) < 320
  const data = detail.isPending || detail.isError || detail.data?.person.id !== account.userId ? undefined : detail.data
  const work = data?.work
  const status = work ? (work.active ? t('Aktivan profil') : t('Profil je na pauzi')) :
    work === null && !drafts.isPending && !drafts.isError && editableDraft(drafts.data ?? [], null) ? t('Nacrt') : undefined
  return <Screen title={t('Moj profil')} onBack={back} testID="my-profile"
    end={<IconButton label={t('Izmenite lične podatke')} icon={PencilSimpleIcon} plain testID="profile-edit"
      onPress={() => router.push('/profil/podaci')} />}>
    <View>
      <View style={[s.intro, stack && s.column]}>
        <Touch onPress={photo} accessibilityLabel={t('Fotografija profila')} testID="profile-photo">
          <Portrait flat size={86} name={name} avatarId={avatarId} />
          <View style={s.camera}><CameraIcon size={16} color={color.paper} weight="bold" /></View>
        </Touch>
        <View style={stack ? s.stacked : s.stretch}>
          <T tone="title" style={stack && s.center}>{name}</T>
          <LinkButton label={t('Pogledajte javni profil')} testID="profile-preview"
            style={stack ? s.centerLink : s.preview} textStyle={s.previewLabel}
            onPress={() => router.push('/osoba/' + account.userId)} />
        </View>
      </View>
      {detail.isError ? <Retry error={detail.error} reload={() => void detail.refetch()} /> :
        data ? <Stats data={data} personal /> : <ListLoading variant="messages" count={1} />}
      <Rule />
      <Row icon={BriefcaseIcon} label={t('Radni profil')} detail={status} onPress={() => router.push('/radni-profil')} />
    </View>
    <Rule />
    <Section title={t('Moje aktivnosti')}>
      <Row icon={ListChecksIcon} label={t('Moji zadaci')} onPress={() => router.push('/moji-zadaci')} />
      <Row icon={PaperPlaneTiltIcon} label={t('Moje prijave')} onPress={() => router.push('/moje-prijave')} />
      <Row icon={CalendarBlankIcon} label={t('Moj raspored')} onPress={() => router.push('/raspored')} />
      <Row icon={StarIcon} label={t('Ocene')} testID="profile-ratings" onPress={() => ratings(account.userId)} />
      <Row icon={WalletIcon} label={t('Moja zarada')} testID="my-earnings" onPress={() => router.push('/zarada')} />
    </Section>
    <Rule />
    <View>
      <Row icon={ChatCircleIcon} label={t('AI razgovori')} onPress={() => router.push('/nacrti')} />
      <Rule />
      <Row icon={GearSixIcon} label={t('Podešavanja')} onPress={() => router.push('/podesavanja')} />
    </View>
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
  const stack = width / Math.max(1, fontScale) < 320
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
  const dismiss = () => { if (!action.pending) { show(null); action.clear() } }
  const report = () => {
    dismiss()
    router.push('/podrska?personId=' + target)
  }
  return <Screen onBack={back} title={t('Javni profil')} testID="public-profile"
    end={!own && !!person && mode !== 'blocked' ? <IconButton label={t('Opcije profila')}
      icon={DotsThreeIcon} plain onPress={() => show('menu')} testID="public-profile-actions" /> : undefined}>
    {mode === 'blocked' ? <Empty title={t('Osoba je blokirana.')} action={t('Nazad')} onPress={back} /> :
      result.isPending ? <ListLoading variant="messages" count={1} /> :
      !data || !person?.name ? <Retry error={result.error} reload={() => void result.refetch()} /> : <>
        <View>
          <View style={[s.intro, stack && s.column]}>
            <Portrait flat size={86} name={person.name} avatarId={person.avatarId} />
            <T tone="title" style={stack ? s.center : s.stretch}>{person.name}</T>
          </View>
          <Stats data={data} />
        </View>
        {work?.bio && <Section title={t('O meni')}><T selectable>{work.bio}</T></Section>}
        {!!work?.photoIds?.length && <WorkGallery ids={work.photoIds} active />}
        <Rule />
        <Section title={t('Komentari')}>
          {comments.length ? comments.map(review => <View key={review.id} style={s.comment}>
            <View style={s.rating}>
              <T tone="action" style={s.stretch}>{review.author?.name || t('Korisnik')}</T>
              <Art name="rating" size={17} />
              <T tone="action">{review.score}</T>
            </View>
            <T tone="small" muted>{review.asWorker ? t('Za obavljen posao') : t('Za objavljeni zadatak')}</T>
            <T selectable>{review.comment}</T>
          </View>) : <T muted style={s.comment}>{t('Nema komentara za prikaz.')}</T>}
          {!!person.reviews && <LinkButton label={t('Sve ocene')} onPress={() => ratings(person.id)} />}
        </Section>
      </>}
    {!own && <Sheet visible={mode === 'menu'} title={t('Opcije profila')} onClose={dismiss}>
      <View>
        <Row icon={FlagIcon} label={t('Prijavite profil ili fotografiju')} onPress={report} />
        <Row icon={ProhibitIcon} label={t('Blokirajte osobu')} testID="block-open" onPress={() => show('block')} />
      </View>
    </Sheet>}
    {!own && person && mode === 'block' && <PersonDialog person={person} testID="block-dialog" submitID="block-confirm"
      label={t('Blokirajte osobu')} onClose={dismiss} onSubmit={block} pending={action.pending}
      error={explain(t, action.error)} destructive>
      <T tone="action">{t('Nećete moći da šaljete jedno drugom privatne poruke ni prijave za zadatke.')}</T>
      <View>
        <T>{t('Blokiranje ne prekida postojeći dogovor. Podrška je dostupna i u podešavanjima.')}</T>
        <LinkButton label={t('Pomoć i podrška')} disabled={action.pending} testID="block-support"
          onPress={() => { dismiss(); router.push('/podrska') }} />
      </View>
    </PersonDialog>}
  </Screen>
}

const s = StyleSheet.create({
  intro: { flexDirection: 'row', alignItems: 'center', gap: 16, paddingTop: 15, paddingBottom: 4 },
  stretch: { flex: 1, minWidth: 0 },
  stacked: { alignItems:'center', maxWidth:'100%' },
  center: { textAlign:'center', maxWidth:'100%' },
  centerLink: { alignSelf:'center', maxWidth:'100%' },
  preview: { minHeight:44, maxWidth:'100%' },
  previewLabel: { fontSize:15, lineHeight:21 },
  column: { flexDirection: 'column', gap: 8 },
  camera: {
    position: 'absolute', bottom: -1, right: -2, width: 29, height: 29, borderRadius: 15,
    backgroundColor: color.green, borderWidth: 2, borderColor: color.paper, alignItems: 'center', justifyContent: 'center',
  },
  stats: { flexDirection: 'row', alignItems: 'stretch', gap: 12, paddingVertical: 15 },
  stat: { minHeight: 54, alignItems: 'center', justifyContent: 'center', gap: 3 },
  divider: { backgroundColor: color.line, width: StyleSheet.hairlineWidth },
  rating: { flexDirection: 'row', alignItems: 'center', gap: 6 },
  comment: { paddingVertical: 14, gap: 6 },
})
