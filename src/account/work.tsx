import { useMemo, useState } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { BellIcon, CaretRightIcon, ClockCounterClockwiseIcon, ListChecksIcon, MapPinIcon, PauseIcon,
  PencilSimpleIcon, PlayIcon, StarIcon, WalletIcon } from '@/ui/icons'
import { useQueryClient } from '@tanstack/react-query'
import { useAccount } from '@/auth/account'
import { Failure } from '@/data/rpc'
import { useCommand, useRead } from '@/data/requests'
import { invalidateInterview } from '@/interview/home-resume'
import { explain } from '@/data/errors'
import { useLocale, useT } from '@/i18n'
import { issue } from '@/jobs/problem'
import { countText } from '@/i18n/quantities'
import { localeTags, marketName } from '@/region'
import { namedAreas } from '@/places/territories'
import { Art } from '@/ui/art'
import { Button, IconButton, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Empty, Rule, Screen, Sheet } from '@/ui/page'
import { ListLoading, Reveal } from '@/ui/loading'
import { color } from '@/ui/theme'
import type { PersonView, WorkerDraft, WorkProfile } from './models.ts'
import { serviceHandoff } from './logic.ts'
import { back, Group, Portrait, Retry, Section, useVisit } from './shared.tsx'
import { changedWork, editableDraft, sameWork, workerRoute, workLinks, workPlaces, type WorkPlace } from './worker.ts'
import { CapacityBadge, CapacityDeclaration, CapacityHelp, capacityConfirmed } from './service-capacity'
import { WorkGallery, WorkPhotoEditor } from './work-photos'

export const useWorkDrafts = (enabled: boolean) =>
  useRead<WorkerDraft[]>('drafts.list', { role: 'WORKER', open: true }, enabled, 12_000)

function openWorker(id?: string) {
  const route = workerRoute(id)
  if (route) router.navigate(route)
}

type Service = WorkProfile['services'][number]

function Services({ items, shared = [], prominent = false }: {
  items: Service[]; shared?: WorkPlace[]; prominent?: boolean
}) {
  const { t, language } = useLocale()
  // workPlaces omits the combined search index for per-service areas.
  // Shared areas belong to on-site work only, never to a remote offer.
  const common = (prominent ? shared.slice(0,2) : shared).map(place => place.label +
    (place.radiusKm ? ' · ' + t('Do {n} km', { n:place.radiusKm }) : '')).join(', ') +
    (prominent && shared.length>2 ? ' +'+(shared.length-2) : '')
  return items.map((service, i) => {
    const { modes } = service
    const areas = !modes.includes('ON_SITE') ? '' : service.territoryIds?.length ? namedAreas(service,language).join(', ') : common
    const handoff = serviceHandoff(service)
    const where = modes.includes('REMOTE') && modes.includes('ON_SITE') ? t('Na lokaciji i na daljinu')
      : modes.includes('REMOTE') ? t('Na daljinu') : t('Na lokaciji')
    return <View key={service.id + '-' + i}>
      {i > 0 && <Rule />}
      <View style={s.offer}>
        <View style={s.offerTitle}>
          <T tone="action" style={s.serviceLabel}>{service.label}</T>
          <CapacityBadge capacity={service.capacity} own/>
        </View>
        <T tone="detail" muted>{where}</T>
        {!!areas && <T tone="detail">{areas}</T>}
        {handoff?.localExchange && <T tone="detail">{t('Lična predaja')} · {handoff.localExchange.city}</T>}
        {handoff?.shippingCountries && <T tone="detail">{t('Slanje predmeta')} · {handoff.shippingCountries
          .map(country => marketName(country, language)).join(', ')}</T>}
      </View>
    </View>
  })
}

function Places({ items }: { items: WorkPlace[] }) {
  const t = useT()
  return items.map((item, i) => <Row key={i} icon={MapPinIcon} label={item.label}
    detail={item.radiusKm ? t('Do {n} km', { n: item.radiusKm }) : undefined} />)
}

export function Bio({ text, published = false }: { text: string | null; published?: boolean }) {
  const t = useT()
  if (!text) return null
  return <Section title={published ? t('Javni opis „O meni“') : t('O meni')}><T style={s.bio} selectable>{text}</T></Section>
}

function WorkIdentity() {
  const { t, language } = useLocale()
  const { account } = useAccount()
  const { width, fontScale } = useWindowDimensions()
  const compact = width / fontScale < 255
  const focused = useIsFocused()
  // Both roles share this public reputation, including while work is paused.
  const detail = useRead<PersonView>('work.person', { userId: account.userId }, focused, 15_000)
  const person = !detail.isError && detail.data?.person?.id === account.userId ? detail.data.person : undefined
  const score = person?.rating?.toLocaleString(localeTags[language], { maximumFractionDigits: 2 })
  const reviews = !person ? t('Ocene') : person.reviews ? countText('review',person.reviews,language) : t('Još nema ocena')
  const id = encodeURIComponent(account.userId)
  return <Group>
    <View style={[s.owner, compact && s.column]}>
      <Portrait name={account.profile.name} avatarId={account.profile.avatarId} size={compact ? 70 : 84} flat/>
      <View style={compact ? s.center : s.copy}>
        <T tone="section" style={compact && s.centerText}>{account.profile.name}</T>
        <Touch accessibilityRole="link" testID="worker-ratings" style={s.link}
          accessibilityLabel={[score, reviews].filter(Boolean).join(', ')} onPress={() => router.push('/ocene/' + id)}>
          {score ? <Art name="rating" size={20} /> : <StarIcon size={19} color={color.secondary}/>}
          <T tone="detail" style={s.shrink}>{score && <T tone="action">{score} · </T>}{reviews}</T>
        </Touch>
        <Touch testID="work-public" style={s.link} onPress={() => router.push('/osoba/' + id)}
          accessibilityLabel={t('Pogledajte javni profil')} accessibilityRole="link">
          <T tone="action" ink={color.green} style={s.shrink}>{t('Javni profil')}</T>
          <CaretRightIcon size={16} color={color.green}/>
        </Touch>
      </View>
    </View>
  </Group>
}

function OfferSummary({ work }: { work: WorkProfile }) {
  const { t, language } = useLocale()
  const [open, show] = useState<'services' | 'places'>()
  const places = useMemo(() => workPlaces(work, language), [work, language])
  const { services } = work
  return <>
    <Section title={t('Usluge koje nudite')}>
      <T tone="detail" muted style={s.private}>{t('Ovaj spisak vidite samo vi.')}</T>
      <Services items={services.slice(0, 2)} shared={places} prominent />
      {services.length > 2 && <LinkButton testID="worker-services" onPress={() => show('services')}
        label={t('Sve usluge ({n})', { n: services.length })} />}
      {places.length > 2 && <LinkButton testID="worker-places" onPress={() => show('places')}
        label={t('Sva područja ({n})', { n: places.length })} />}
      <CapacityHelp/>
    </Section>
    <Sheet title={open === 'services' ? t('Usluge') : t('Područje rada')} visible={!!open} onClose={() => show(undefined)}>
      {open === 'services' ? <Services items={services} shared={places}/> : <Places items={places} />}
    </Sheet>
  </>
}

function WorkAccess({ work, disabled, toggle }: { work: WorkProfile; disabled: boolean; toggle: () => void }) {
  const t = useT()
  const { account } = useAccount()
  const { alerts, quiet, jobs } = workLinks(work, account.preferences)
  const visibility = work.active ? t('Aktivan profil') : t('Profil je na pauzi')
  const action = work.active ? t('Pauzirajte profil') : t('Aktivirajte profil')
  const Toggle = work.active ? PauseIcon : PlayIcon
  const setting = alerts === 'OFF' ? t('Obaveštenja su isključena') :
    alerts === 'PAUSED' ? t('Obaveštenja su na pauzi') : t('Obaveštenja su uključena')
  return <>
    <Group>
      <Touch quiet style={s.control} onPress={toggle} disabled={disabled} testID="worker-toggle"
        accessibilityLabel={visibility + '. ' + action}>
        <View style={s.controlIcon}><Toggle size={23} color={color.green}/></View>
        <View style={s.copy}>
          <T>{visibility}</T>
          <T tone="detail" ink={color.green}>{action}</T>
        </View>
      </Touch>
      <Rule />
      <Row label={t('Preporuke zadataka')} icon={BellIcon} testID="worker-notifications"
        detail={quiet ? setting + ' · ' + t('Tihi period') + ' ' + quiet : setting}
        onPress={() => router.push('/podesavanja/obavestenja')} />
    </Group>
    <Group>
      <Row icon={ListChecksIcon} testID="worker-jobs" label={work.active ? t('Zadaci za mene') : t('Pogledajte zadatke')}
        onPress={() => router.navigate(jobs)} />
      <Rule />
      <Row icon={WalletIcon} testID="worker-earnings" label={t('Moja zarada')} onPress={() => router.push('/zarada')} />
    </Group>
  </>
}

function DraftLink({ draft, disabled }: { draft: WorkerDraft; disabled: boolean }) {
  const t = useT()
  return <Group>
    <Row icon={ClockCounterClockwiseIcon} label={t('Nastavite nacrt')} testID="worker-continue"
      disabled={disabled} onPress={() => openWorker(draft.id)} />
  </Group>
}

export function WorkScreen() {
  const {t,language} = useLocale()
  const focused = useIsFocused()
  const visit = useVisit()
  const { account } = useAccount()
  const cache = useQueryClient()
  const result = useRead<WorkProfile | null>('work.profile', {}, focused, 15_000)
  const drafts = useWorkDrafts(focused)
  const action = useCommand()
  const [confirm, setConfirm] = useState<WorkProfile | null>(null)
  const [gallery, setGallery] = useState<WorkProfile>()
  const work = result.data
  const list = drafts.isPending || drafts.isError ? undefined : drafts.data
  const draft = list && work !== undefined ? editableDraft(list, work) : undefined
  const stale = (action.error instanceof Failure && action.error.code === 'STALE')
    || (!!confirm && !sameWork(confirm, work))
  const busy = result.isFetching || action.pending
  const editBusy = busy || drafts.isFetching
  const retry = () => {
    setConfirm(null)
    action.clear()
    void result.refetch({ cancelRefetch: false })
    if (stale) void drafts.refetch({ cancelRefetch: false })
  }
  const error = result.error || (work && work.userId !== account.userId ? new Failure('UNAVAILABLE') : null)
  async function edit() {
    if (!work || error || editBusy || confirm) return
    if (stale) return retry()
    if (drafts.isError) {
      void drafts.refetch({ cancelRefetch: false })
      return
    }
    if (!list) return
    if (draft) return openWorker(draft.id)
    const current = visit()
    const receipt = await action.run('work.edit', { version: work.version }, ['drafts.list'])
    if (receipt?.id && current()) openWorker(receipt.id)
  }
  async function change() {
    if (!confirm || error || busy || stale) return
    if (!confirm.active && !capacityConfirmed(confirm.services)) return
    const receipt = await action.run(confirm.active ? 'work.pause' : 'work.resume',
      { version: confirm.version, ...(!confirm.active && {confirmCapacity:true,previousIds:confirm.photoIds ?? []}) })
    if (!receipt) return
    cache.setQueryData<WorkProfile | null>(['work.profile', {}], latest => changedWork(latest, confirm, receipt))
    invalidateInterview(cache, 'WORKER', true)
    setConfirm(null)
  }
  const update = <LinkButton label={t('Učitajte sačuvane podatke')} onPress={retry} disabled={busy} />
  const loading = result.isPending || (!work && drafts.isPending)
  const editControl = !error && work && <IconButton plain icon={PencilSimpleIcon} ink={color.green}
    style={s.edit} label={t('Izmenite radni profil')}
    testID={drafts.isError ? 'worker-drafts-retry' : draft ? 'worker-continue' : list ? 'worker-edit' : 'worker-edit-loading'}
    disabled={!!confirm || editBusy || drafts.isPending} onPress={() => void edit()} />
  return <Screen title={t('Radni profil')} onBack={back} end={editControl} wash testID="worker-profile">
    {error ? <Retry error={error} reload={retry} /> : loading ? <ListLoading variant="messages" count={3} /> :
      <Reveal style={s.list}>
        <WorkIdentity />
        {work ? <>
          <Notice text={confirm ? undefined : explain(t, action.error)} />
          {stale || drafts.isError || draft ? <LinkButton style={s.resume} disabled={editBusy || !!confirm}
            onPress={() => void edit()} label={stale ? t('Učitajte sačuvane podatke') :
              drafts.isError ? t('Pokušajte ponovo') : t('Nastavite razgovor')} /> : null}
          <WorkGallery ids={work.photoIds} active={work.active} onEdit={() => setGallery(work)} disabled={busy || stale} />
          <OfferSummary work={work} />
          <Bio text={work.bio} published={work.active} />
          <WorkAccess work={work} disabled={busy || stale} toggle={() => { action.clear(); setConfirm(work) }} />
        </> : draft ? <>
          <DraftLink draft={draft} disabled={editBusy || stale} />
          <T tone="detail" muted>{t('Nacrt vidite samo vi.')}</T>
        </> : list && <Empty art="workProfile" title={t('Šta možete da radite?')}
          detail={t('Opišite čime se bavite i gde radite da biste dobili preporuke zadataka.')}
          action={t('Napravite radni profil')} onPress={() => { if (!editBusy) openWorker() }} />}
      </Reveal>}
    {!error && !loading && drafts.isError && <Group>
      <Row icon={ClockCounterClockwiseIcon} label={t('Svi nacrti')} detail={t('Podaci nisu učitani')} onPress={() => router.push('/nacrti')} />
      {!work && <LinkButton label={t('Pokušajte ponovo')} testID="worker-drafts-retry" disabled={drafts.isFetching}
        onPress={() => void drafts.refetch({ cancelRefetch: false })} />}
    </Group>}
    {!!list && list.length > (draft ? 1 : 0) && <LinkButton label={t('Svi nacrti')} onPress={() => router.push('/nacrti')} />}
    {gallery?.userId === account.userId && <WorkPhotoEditor initial={gallery} current={error ? undefined : work}
      refreshing={result.isFetching} onClose={() => setGallery(undefined)}
      refresh={async () => {
        const latest = await result.refetch({ cancelRefetch: false })
        return !latest.isError && latest.data?.userId === account.userId ? latest.data : undefined
      }} />}
    <Sheet visible={!!confirm} title={confirm?.active ? t('Pauzirajte profil') : t('Aktivirajte profil')}
      onClose={() => { if (!action.pending) { setConfirm(null); action.clear() } }}>
      <T>{confirm?.active ? t('Na pauzi se opis „O meni“ ne prikazuje i ne dobijate preporuke zadataka.') :
        t('Opis „O meni“ će opet biti javan i dobijaćete preporuke zadataka.')}</T>
      {!!confirm?.photoIds?.length && <T>{t('Radovi su javni samo dok je radni profil aktivan.')}</T>}
      <T muted>{t('Postojeći dogovori i ocene ostaju sačuvani.')}</T>
      {(draft || !list) && <T muted>{t('Za sledeću izmenu profila biće vam potreban nov nacrt.')}</T>}
      {confirm && !confirm.active && !stale && !error && <View>
        <Services items={confirm.services} shared={workPlaces(confirm,language)}/>
        <CapacityHelp/>
        <CapacityDeclaration services={confirm.services}/>
      </View>}
      <Notice text={stale ? t('Podaci su se promenili. Osvežite prikaz pre potvrde.') : issue(action.error,t,language)} />
      {stale || error ? update : <Button disabled={busy || !!confirm && !confirm.active && !capacityConfirmed(confirm.services)}
        label={confirm?.active ? t('Pauzirajte profil') : t('Aktivirajte profil')} onPress={change}
        loading={action.pending} testID="worker-confirm" />}
    </Sheet>
  </Screen>
}

const s = StyleSheet.create({
  list: { gap: 17 },
  owner: {flexDirection:'row',alignItems:'center',gap:18,paddingTop:15,paddingBottom:8},
  column:{flexDirection:'column',gap:10},
  center:{alignItems:'center',maxWidth:'100%'},
  centerText:{textAlign:'center'},
  link:{flexDirection:'row',alignItems:'center',gap:6,minHeight:44,maxWidth:'100%'},
  shrink:{flexShrink:1},
  edit:{backgroundColor:color.tint},
  resume:{alignSelf:'flex-start'},
  private:{paddingTop:13},
  copy: { flex: 1, minWidth: 0 },
  offer: { gap:4, paddingVertical:14 },
  offerTitle: { flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', justifyContent: 'space-between',
    columnGap: 10, rowGap: 4 },
  serviceLabel: { maxWidth: '100%' },
  controlIcon:{width:32,alignItems:'center'},
  control: { flexDirection: 'row', alignItems: 'center', gap: 13, minHeight: 60, paddingVertical: 13 },
  bio: { paddingVertical: 13 },
})
