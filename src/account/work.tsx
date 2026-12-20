import { useState } from 'react'
import { View } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { PencilSimpleIcon, PauseIcon, PlayIcon } from 'phosphor-react-native'
import { useCommand, useRead } from '@/data/requests'
import { explain } from '@/data/errors'
import { useLocale, useT } from '@/i18n'
import { placeById, placeName } from '@/places'
import { Art } from '@/ui/art'
import { Button, LinkButton, Notice, Row, T } from '@/ui/controls'
import { Empty, Loading, Rule, Screen, Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import type { WorkerDraft, WorkProfile } from './models.ts'
import { back, Group, Retry, Section, useVisit } from './shared.tsx'

export const useWorkDrafts = (enabled: boolean) =>
  useRead<WorkerDraft[]>('drafts.list', { role: 'WORKER', open: true }, enabled)

function start() { router.push('/nova?role=WORKER') }
function continueDraft(id: string) { router.push('/nova?role=WORKER&draftId=' + encodeURIComponent(id)) }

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
    {work.areas.length > 0 && <Section title={t('Područje rada')}>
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

function DraftLink({ draft }: { draft: WorkerDraft }) {
  const t = useT()
  return <Group>
    <Row art="chat" label={t('Nastavite nacrt')} testID="worker-continue"
      detail={draft.stage === 'READY' ? t('Spremno za pregled') : t('AI razgovori')}
      onPress={() => continueDraft(draft.id)} />
  </Group>
}

export function WorkScreen() {
  const t = useT()
  const focused = useIsFocused()
  const visit = useVisit()
  const result = useRead<WorkProfile | null>('work.profile', {}, focused)
  const drafts = useWorkDrafts(focused)
  const action = useCommand()
  const [confirm, setConfirm] = useState<WorkProfile | null>(null)
  const work = result.data
  const draft = drafts.data?.[0]
  async function edit() {
    if (!work) return
    const current = visit()
    const receipt = await action.run('work.edit', { version: work.version }, ['drafts.list'])
    if (receipt && current()) continueDraft(receipt.id)
  }
  async function change() {
    if (!confirm) return
    const receipt = await action.run(confirm.active ? 'work.pause' : 'work.resume', { version: confirm.version },
      ['work.profile', 'work.person', 'home', 'tasks.list'])
    if (receipt) setConfirm(null)
  }
  const retry = () => { void result.refetch(); void drafts.refetch() }
  const error = result.error || drafts.error
  return <Screen title={t('Radni profil')} onBack={back} wash testID="worker-profile">
    {error ? <Retry error={error} reload={retry} /> : result.isPending || drafts.isPending ? <Loading /> :
      work ? <>
        <Group>
          <View style={{ flexDirection: 'row', alignItems: 'center', gap: 14, paddingVertical: 17 }}>
            <Art name="tool" size={54} />
            <View style={{ flex: 1, gap: 4 }}>
              <T tone="card" ink={work.active ? color.green : color.amber}>
                {work.active ? t('Aktivan profil') : t('Profil je na pauzi')}
              </T>
              <T tone="detail" muted>{work.active ? t('Drugi mogu videti vaše usluge.') :
                t('Postojeći dogovori i ocene ostaju sačuvani.')}</T>
            </View>
          </View>
          <Rule />
          <Row label={work.active ? t('Pauzirajte profil') : t('Aktivirajte profil')}
            icon={work.active ? PauseIcon : PlayIcon} disabled={action.pending} testID="worker-toggle"
            onPress={() => { action.clear(); setConfirm(work) }} />
        </Group>
        {draft && <DraftLink draft={draft} />}
        <WorkDetails work={work} />
        <Notice text={confirm ? undefined : explain(t, action.error)} />
        <Button variant="secondary" icon={PencilSimpleIcon} label={t('Izmenite radni profil')}
          loading={!confirm && action.pending} disabled={!!confirm} onPress={edit} testID="worker-edit" />
      </> : draft ? <DraftLink draft={draft} /> : <Empty art="tool" title={t('Šta možete da radite?')}
        detail={t('Opišite usluge i područje rada. Profil postaje vidljiv tek posle vaše potvrde.')}
        action={t('Napravite radni profil')} onPress={start} />}
    {!!drafts.data && drafts.data.length > 1 && <LinkButton label={t('Svi nacrti')} onPress={() => router.push('/nacrti')} />}
    <Sheet visible={!!confirm} title={confirm?.active ? t('Pauzirajte profil') : t('Aktivirajte profil')}
      onClose={() => { if (!action.pending) { setConfirm(null); action.clear() } }}>
      <T>{confirm?.active ? t('Usluge se neće prikazivati drugima i nećete dobijati nove preporuke.') :
        t('Vaše usluge će biti vidljive i ponovo ćete dobijati preporuke.')}</T>
      <T muted>{t('Postojeći dogovori i ocene ostaju sačuvani.')}</T>
      <Notice text={explain(t, action.error)} />
      <Button label={confirm?.active ? t('Pauzirajte profil') : t('Aktivirajte profil')} onPress={change}
        loading={action.pending} testID="worker-confirm" />
    </Sheet>
  </Screen>
}
