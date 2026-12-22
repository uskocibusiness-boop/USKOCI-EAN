import { useMemo, useState, type ReactNode } from 'react'
import { ActivityIndicator, StyleSheet, View, useWindowDimensions } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { BellIcon, CheckCircleIcon, EyeSlashIcon, PencilSimpleIcon, PauseIcon, PlayIcon } from '@/ui/icons'
import { useQueryClient } from '@tanstack/react-query'
import { useAccount } from '@/auth/account'
import { Failure } from '@/data/rpc'
import { useCommand, useRead } from '@/data/requests'
import { explain } from '@/data/errors'
import { useLocale, useT } from '@/i18n'
import { issue } from '@/jobs/problem'
import { marketName } from '@/region'
import { Art } from '@/ui/art'
import { Button, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Empty, Rule, Screen, Sheet } from '@/ui/page'
import { ListLoading, Reveal } from '@/ui/loading'
import { color } from '@/ui/theme'
import type { WorkerDraft, WorkProfile } from './models.ts'
import { serviceHandoff } from './logic.ts'
import { back, Group, Portrait, Retry, Section, useVisit } from './shared.tsx'
import { changedWork, editableDraft, sameWork, workerRoute, workLinks, workPlaces, type WorkPlace } from './worker.ts'
import { CapacityBadge, CapacityDeclaration, CapacityHelp, capacityConfirmed } from './service-capacity'

export const useWorkDrafts = (enabled: boolean) =>
  useRead<WorkerDraft[]>('drafts.list', { role: 'WORKER', open: true }, enabled, 12_000)

function openWorker(id?: string) {
  const route = workerRoute(id)
  if (route) router.navigate(route)
}

type Service = WorkProfile['services'][number]

function Services({ items, prominent = false }: { items: Service[]; prominent?: boolean }) {
  const { t, language } = useLocale()
  return items.map((service, i) => {
    const { modes } = service
    const handoff = serviceHandoff(service)
    const where = modes.includes('REMOTE') && modes.includes('ON_SITE') ? t('Na lokaciji i na daljinu')
      : modes.includes('REMOTE') ? t('Na daljinu') : t('Na lokaciji')
    return <View key={service.id + '-' + i}>
      {i > 0 && <Rule />}
      <View style={s.offer}>
        <View>
          <Art name={modes.includes('ON_SITE') ? 'map' : 'remote'} size={prominent ? 37 : 31} />
          {modes.includes('ON_SITE') && modes.includes('REMOTE') &&
            <View style={s.both}><Art name="remote" size={prominent ? 20 : 17}/></View>}
        </View>
        <View style={s.copy}>
          <T tone={prominent ? 'action' : 'body'}>{service.label}</T>
          <View style={s.parts}><T tone="detail" muted>{where}</T><CapacityBadge capacity={service.capacity} own/></View>
          {handoff?.localExchange && <T tone="detail">{t('Lična predaja')} · {handoff.localExchange.city}</T>}
          {handoff?.shippingCountries && <T tone="detail">{t('Slanje predmeta')} · {handoff.shippingCountries
            .map(country => marketName(country, language)).join(', ')}</T>}
        </View>
      </View>
    </View>
  })
}

function Places({ items }: { items: WorkPlace[] }) {
  const t = useT()
  return items.map((item, i) => <Row key={i} art={item.art} label={item.label}
    detail={item.radiusKm ? t('Do {n} km', { n: item.radiusKm }) : undefined} />)
}

function Bio({ text }: { text: string | null }) {
  const t = useT()
  if (!text) return null
  return <Section title={t('O meni')}><T style={s.bio} selectable>{text}</T></Section>
}

// The public view receives no account preferences, draft or owner actions.
export function WorkDetails({ work }: { work: WorkProfile }) {
  const { t, language } = useLocale()
  const places = workPlaces(work, language)
  return <>
    <Section title={t('Usluge')}><Services items={work.services} /><CapacityHelp/></Section>
    {places.length > 0 && <Section title={t('Područje rada')}><Places items={places} /></Section>}
    <Bio text={work.bio} />
  </>
}

function OfferSummary({ work, edit }: { work: WorkProfile; edit: ReactNode }) {
  const { t, language } = useLocale()
  const { width, fontScale } = useWindowDimensions()
  const compact = width / fontScale < 200
  const [open, show] = useState<'services' | 'places'>()
  const places = useMemo(() => workPlaces(work, language), [work, language])
  const { services } = work
  const { account } = useAccount()
  const first = places[0]
  return <Group>
    <Touch onPress={() => router.push('/osoba/' + encodeURIComponent(work.userId))}
      style={[s.owner, compact && { gap: 7 }]} testID="work-public" accessibilityLabel={t('Pogledajte javni profil')}>
      <Portrait name={account.profile.name} avatarId={account.profile.avatarId} size={compact ? 46 : 54} flat/>
      <View style={s.copy}>
        <T tone="card">{account.profile.name}</T>
        <T tone="detail" maxFontSizeMultiplier={compact ? 1.7 : undefined} ink={color.green}>{t('Pogledajte javni profil')}</T>
      </View>
      <Art name="workProfile" size={39}/>
    </Touch>
    <Rule />
    {edit}
    <Rule />
    <Services items={services.slice(0, 2)} prominent />
    {services.length > 2 && <LinkButton testID="worker-services" onPress={() => show('services')}
      label={t('Sve usluge ({n})', { n: services.length })} />}
    <CapacityHelp/>
    {first && <>
      <Rule />
      <View style={s.offer}>
        <Art name={places.length === 1 ? first.art : 'map'} size={32} />
        <View style={s.copy}>
          <T tone="small" muted>{t('Područje rada')}</T>
          {places.slice(0, 2).map((place, i) => <T key={i}>
            {place.label}{place.radiusKm ? ' · ' + t('Do {n} km', { n: place.radiusKm }) : ''}
          </T>)}
        </View>
      </View>
      {places.length > 2 && <LinkButton testID="worker-places" onPress={() => show('places')}
        label={t('Sva područja ({n})', { n: places.length })} />}
    </>}
    <Sheet title={open === 'services' ? t('Usluge') : t('Područje rada')} visible={!!open} onClose={() => show(undefined)}>
      {open === 'services' ? <Services items={services} /> : <Places items={places} />}
    </Sheet>
  </Group>
}

function WorkAccess({ work, disabled, toggle }: { work: WorkProfile; disabled: boolean; toggle: () => void }) {
  const t = useT()
  const { account } = useAccount()
  const { alerts, quiet, jobs } = workLinks(work, account.preferences)
  const visibility = work.active ? t('Aktivan profil') : t('Profil je na pauzi')
  const detail = work.active ? t('Drugi mogu videti vaše usluge.') : t('Vaše usluge nisu vidljive drugima.')
  const action = work.active ? t('Pauzirajte profil') : t('Aktivirajte profil')
  const Toggle = work.active ? PauseIcon : PlayIcon
  const setting = alerts === 'OFF' ? t('Obaveštenja su isključena') :
    alerts === 'PAUSED' ? t('Obaveštenja su na pauzi') : t('Obaveštenja su uključena')
  return <>
    <Group>
      <Touch quiet style={s.control} onPress={toggle} disabled={disabled} testID="worker-toggle"
        accessibilityLabel={visibility + '. ' + detail + ' ' + action}>
        {work.active ? <CheckCircleIcon size={24} color={color.green} weight="fill" /> :
          <EyeSlashIcon size={24} color={color.amber} />}
        <View style={s.copy}>
          <T>{visibility}</T>
          <T tone="detail" muted>{detail}</T>
        </View>
        <Toggle size={20} weight="fill" color={color.green} />
      </Touch>
      <Rule />
      <Row label={t('Preporuke zadataka')} icon={BellIcon} testID="worker-notifications"
        detail={quiet ? setting + ' · ' + t('Tihi period') + ' ' + quiet : setting}
        onPress={() => router.push('/podesavanja/obavestenja')} />
    </Group>
    <Group>
      <Row art="tasks" testID="worker-jobs" label={work.active ? t('Zadaci za mene') : t('Pogledajte zadatke')}
        onPress={() => router.navigate(jobs)} />
      <Rule />
      <Row art="money" testID="worker-earnings" label={t('Moja zarada')} onPress={() => router.push('/zarada')} />
    </Group>
  </>
}

function DraftLink({ draft, disabled }: { draft: WorkerDraft; disabled: boolean }) {
  const t = useT()
  return <Group>
    <Row art="resume" label={t('Nastavite nacrt')} testID="worker-continue"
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
      { version: confirm.version, ...(!confirm.active && {confirmCapacity:true}) },
      ['work.profile', 'work.person', 'home.feed', 'tasks.search', 'tasks.get', 'applications.get', 'drafts.list'])
    if (!receipt) return
    cache.setQueryData<WorkProfile | null>(['work.profile', {}], latest => changedWork(latest, confirm, receipt))
    setConfirm(null)
  }
  const update = <LinkButton label={t('Učitajte sačuvane podatke')} onPress={retry} disabled={busy} />
  const loading = result.isPending || (!work && drafts.isPending)
  // The same visible action resumes a compatible draft. Loading drafts must
  // never hide the saved profile or permit an accidental second edit.
  const editControl = <Row icon={PencilSimpleIcon} label={t('Izmenite radni profil')}
    detail={stale ? t('Učitajte sačuvane podatke') : drafts.isError ? t('Pokušajte ponovo') :
      draft ? t('Nastavite razgovor') : undefined}
    testID={drafts.isError ? 'worker-drafts-retry' : draft ? 'worker-continue' : list ? 'worker-edit' : 'worker-edit-loading'}
    disabled={!!confirm || editBusy || drafts.isPending} onPress={() => void edit()}
    trailing={!confirm && (action.pending || drafts.isPending)
      ? <ActivityIndicator color={color.green} accessibilityLabel={t('Učitavanje')} /> : undefined} />
  return <Screen title={t('Radni profil')} onBack={back} wash testID="worker-profile">
    {error ? <Retry error={error} reload={retry} /> : loading ? <ListLoading variant="messages" count={3} /> :
      work ? <Reveal style={s.list}>
        <OfferSummary work={work} edit={editControl} />
        <Notice text={confirm ? undefined : explain(t, action.error)} />
        <WorkAccess work={work} disabled={busy || stale} toggle={() => { action.clear(); setConfirm(work) }} />
        <Bio text={work.bio} />
      </Reveal> : draft ? <>
        <DraftLink draft={draft} disabled={editBusy || stale} />
        <T tone="detail" muted>{t('Vaše usluge nisu vidljive drugima.')}</T>
      </> : list && <Empty art="workProfile" title={t('Šta možete da radite?')}
        detail={t('Opišite usluge i područje rada. Profil postaje vidljiv tek posle vaše potvrde.')}
        action={t('Napravite radni profil')} onPress={() => { if (!editBusy) openWorker() }} />}
    {!error && !loading && drafts.isError && <Group>
      <Row art="resume" label={t('Svi nacrti')} detail={t('Podaci nisu učitani')} onPress={() => router.push('/nacrti')} />
      {!work && <LinkButton label={t('Pokušajte ponovo')} testID="worker-drafts-retry" disabled={drafts.isFetching}
        onPress={() => void drafts.refetch({ cancelRefetch: false })} />}
    </Group>}
    {!!list && list.length > (draft ? 1 : 0) && <LinkButton label={t('Svi nacrti')} onPress={() => router.push('/nacrti')} />}
    <Sheet visible={!!confirm} title={confirm?.active ? t('Pauzirajte profil') : t('Aktivirajte profil')}
      onClose={() => { if (!action.pending) { setConfirm(null); action.clear() } }}>
      <T>{confirm?.active ? t('Usluge se neće prikazivati drugima i nećete dobijati nove preporuke.') :
        t('Vaše usluge će biti vidljive i ponovo ćete dobijati preporuke.')}</T>
      <T muted>{t('Postojeći dogovori i ocene ostaju sačuvani.')}</T>
      {(draft || !list) && <T muted>{t('Za sledeću izmenu profila biće vam potreban nov nacrt.')}</T>}
      {confirm && !confirm.active && !stale && !error && <View>
        <Services items={confirm.services}/>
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
  owner: {flexDirection:'row',alignItems:'center',gap:14,paddingVertical:15},
  parts:{flexDirection:'row',flexWrap:'wrap',alignItems:'center',gap:7},
  copy: { flex: 1, minWidth: 0, gap: 4 },
  both: { position:'absolute',right:-4,bottom:-3,padding:1,borderRadius:14,backgroundColor:color.paper },
  offer: { flexDirection: 'row', alignItems: 'center', gap: 13, paddingVertical: 13 },
  control: { flexDirection: 'row', alignItems: 'center', gap: 13, minHeight: 60, paddingVertical: 13 },
  bio: { paddingVertical: 13 },
})
