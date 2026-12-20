import { useState } from 'react'
import { View, useWindowDimensions } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { PencilSimpleIcon, PauseIcon, PlayIcon } from 'phosphor-react-native'
import { useQueryClient } from '@tanstack/react-query'
import { useAccount } from '@/auth/account'
import { Failure } from '@/data/rpc'
import { useCommand, useRead } from '@/data/requests'
import { explain } from '@/data/errors'
import { useLocale, useT } from '@/i18n'
import { placeById, placeName } from '@/places'
import { territoryName } from '@/places/territories'
import { Art } from '@/ui/art'
import { Button, LinkButton, Notice, Row, T } from '@/ui/controls'
import { Empty, Rule, Screen, Sheet } from '@/ui/page'
import { ListLoading, Reveal } from '@/ui/loading'
import { color } from '@/ui/theme'
import type { WorkerDraft, WorkProfile } from './models.ts'
import { back, Group, Retry, Section, useVisit } from './shared.tsx'
import { changedWork, editableDraft, sameWork, workerRoute } from './worker.ts'

export const useWorkDrafts = (enabled: boolean) =>
  useRead<WorkerDraft[]>('drafts.list', { role: 'WORKER', open: true }, enabled, 0)

function openWorker(id?: string) {
  const route = workerRoute(id)
  if (route) router.navigate(route)
}

export function WorkDetails({ work }: { work: WorkProfile }) {
  const { t, language } = useLocale()
  return <>
    <Section title={t('Usluge')}>
      {work.services.map((service, index) => {
        const { modes } = service
        const where = modes.includes('REMOTE') && modes.includes('ON_SITE') ? t('Na lokaciji i na daljinu')
          : modes.includes('REMOTE') ? t('Na daljinu') : t('Na lokaciji')
        const as = service.capacity === 'PRIVATE' ? t('Privatno lice') : t('Poslovni korisnik')
        return <View key={service.id + '-' + index}>
          {index > 0 && <Rule />}
          <Row art={modes.includes('ON_SITE') ? 'tool' : 'remote'} label={service.label} detail={where + ' · ' + as} />
        </View>
      })}
    </Section>
    {!!(work.areas.length || work.territories?.length) && <Section title={t('Područje rada')}>
      {work.territories?.map(item => <Row key={item.id} art={item.kind === 'PLACE' ? 'pin' : 'map'}
        label={territoryName(item,language)} />)}
      {work.areas.map((area, index) => {
        const place = placeById(area.placeId)
        return <Row key={area.placeId + '-' + index} art="pin" label={place ? placeName(place, language) : area.name}
          detail={work.radiusKm ? t('Do {n} km', { n: work.radiusKm }) : undefined} />
      })}
    </Section>}
    {work.bio && <Section title={t('O meni')}>
      <T style={{ paddingVertical: 13 }} selectable>{work.bio}</T>
    </Section>}
  </>
}

function DraftLink({ draft, disabled }: { draft: WorkerDraft; disabled: boolean }) {
  const t = useT()
  return <Group>
    <Row art="chat" label={t('Nastavite nacrt')} testID="worker-continue"
      detail={draft.stage === 'READY' ? t('Spremno za pregled') : t('AI razgovori')}
      disabled={disabled} onPress={() => openWorker(draft.id)} />
  </Group>
}

export function WorkScreen() {
  const t = useT()
  const focused = useIsFocused()
  const visit = useVisit()
  const { width, fontScale } = useWindowDimensions()
  const narrow = width / Math.max(1, fontScale) < 285
  const { account } = useAccount()
  const cache = useQueryClient()
  const result = useRead<WorkProfile | null>('work.profile', {}, focused, 0)
  const drafts = useWorkDrafts(focused)
  const action = useCommand()
  const [confirm, setConfirm] = useState<WorkProfile | null>(null)
  const work = result.data
  const draft = editableDraft(drafts.data ?? [], work ?? null)
  const stale = (action.error instanceof Failure && action.error.code === 'STALE')
    || (!!confirm && !sameWork(confirm, work))
  const busy = result.isFetching || drafts.isFetching || action.pending
  const retry = () => {
    setConfirm(null)
    action.clear()
    void result.refetch()
    void drafts.refetch()
  }
  const error = result.error || drafts.error || (work && work.userId !== account.userId ? new Failure('UNAVAILABLE') : null)
  async function edit() {
    if (!work || draft || error || busy || stale) return
    const current = visit()
    const receipt = await action.run('work.edit', { version: work.version }, ['drafts.list'])
    if (receipt?.id && current()) openWorker(receipt.id)
  }
  async function change() {
    if (!confirm || error || busy || stale) return
    const receipt = await action.run(confirm.active ? 'work.pause' : 'work.resume', { version: confirm.version },
      ['work.profile', 'work.person', 'home.feed', 'tasks.search', 'drafts.list'])
    if (!receipt) return
    cache.setQueryData<WorkProfile | null>(['work.profile', {}], latest => changedWork(latest, confirm, receipt))
    setConfirm(null)
  }
  const update = <LinkButton label={t('Učitajte sačuvane podatke')} onPress={retry} disabled={busy} />
  return <Screen title={t('Radni profil')} onBack={back} wash testID="worker-profile">
    {error ? <Retry error={error} reload={retry} /> : result.isPending || drafts.isPending ? <ListLoading variant="messages" count={3} /> :
      work ? <Reveal style={{ gap: 16 }}>
        <Group>
          <View style={{ flexDirection: narrow ? 'column' : 'row', alignItems: 'center', gap: 14, paddingVertical: 17 }}>
            <Art name="tool" size={54} />
            <View style={{ flex: narrow ? undefined : 1, gap: 4 }}>
              <T tone="card" ink={work.active ? color.green : color.amber}>
                {work.active ? t('Aktivan profil') : t('Profil je na pauzi')}
              </T>
              <T tone="detail" muted>{work.active ? t('Drugi mogu videti vaše usluge.') :
                t('Postojeći dogovori i ocene ostaju sačuvani.')}</T>
            </View>
          </View>
          <Rule />
          <Row label={work.active ? t('Pauzirajte profil') : t('Aktivirajte profil')}
            icon={work.active ? PauseIcon : PlayIcon} disabled={busy || stale} testID="worker-toggle"
            onPress={() => { action.clear(); setConfirm(work) }} />
        </Group>
        {draft && <DraftLink draft={draft} disabled={busy || stale} />}
        <WorkDetails work={work} />
        <Notice text={confirm ? undefined : explain(t, action.error)} />
        {!confirm && stale ? update : !draft && <Button variant="secondary" icon={PencilSimpleIcon} label={t('Izmenite radni profil')}
          loading={!confirm && action.pending} disabled={!!confirm || busy} onPress={edit} testID="worker-edit" />}
      </Reveal> : draft ? <DraftLink draft={draft} disabled={busy || stale} /> : <Empty art="tool" title={t('Šta možete da radite?')}
        detail={t('Opišite usluge i područje rada. Profil postaje vidljiv tek posle vaše potvrde.')}
        action={t('Napravite radni profil')} onPress={() => { if (!busy) openWorker() }} />}
    {!!drafts.data && drafts.data.length > (draft ? 1 : 0) && <LinkButton label={t('Svi nacrti')} onPress={() => router.push('/nacrti')} />}
    <Sheet visible={!!confirm} title={confirm?.active ? t('Pauzirajte profil') : t('Aktivirajte profil')}
      onClose={() => { if (!action.pending) { setConfirm(null); action.clear() } }}>
      <T>{confirm?.active ? t('Usluge se neće prikazivati drugima i nećete dobijati nove preporuke.') :
        t('Vaše usluge će biti vidljive i ponovo ćete dobijati preporuke.')}</T>
      <T muted>{t('Postojeći dogovori i ocene ostaju sačuvani.')}</T>
      {draft && <T muted>{t('Za sledeću izmenu profila biće vam potreban nov nacrt.')}</T>}
      <Notice text={stale ? t('Podaci su se promenili. Osvežite prikaz pre potvrde.') : explain(t, action.error)} />
      {stale || error ? update : <Button disabled={busy} label={confirm?.active ? t('Pauzirajte profil') : t('Aktivirajte profil')} onPress={change}
        loading={action.pending} testID="worker-confirm" />}
    </Sheet>
  </Screen>
}
