import { useState } from 'react'
import { ActivityIndicator, View } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { TrashIcon } from '@/ui/icons'
import { back, Group, Retry, useVisit } from '@/account/shared'
import { explain } from '@/data/errors'
import { useCommand, useRead } from '@/data/requests'
import { Failure } from '@/data/rpc'
import { useLocale, useT, type Translator } from '@/i18n'
import { Button, LinkButton, Notice, Row, T } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Empty, Rule, Screen, Sheet, useBack } from '@/ui/page'
import { Summary } from './agenda.tsx'
import { useConversation } from './conversation.ts'
import { dayText, intervalText } from './dates.ts'
import { initialDraft, prepare, removal, type Draft } from './draft.ts'
import { EntryFields } from './fields.tsx'
import { canEdit, sameRevision, type Scheduled } from './models.ts'

function problem(t: Translator, code?: string) {
  switch (code) {
    case 'UNAVAILABLE': return t('Ovaj sadržaj više nije dostupan.')
    case 'INVALID_INPUT': return t('Proverite unesene podatke.')
    case 'INVALID_LOCAL_TIME': return t('Ovo vreme ne postoji zbog pomeranja sata. Izaberite drugo vreme.')
    case 'AMBIGUOUS': return t('Sat se vraća. Izaberite koje vreme želite.')
    case 'INVALID_CLOCK': return t('Upišite vreme od 00:00 do 23:59.')
    case 'END_BEFORE_START': return t('Kraj mora biti posle početka.')
    case 'REMINDER_PAST': return t('Vreme podsetnika je prošlo. Izaberite kasnije vreme.')
  }
}

export function EditEntry({ id, day }: { id: string; day?: string }) {
  const t = useT()
  const focused = useIsFocused()
  const result = useRead<Scheduled>('schedule.get', { agreementId: id }, focused, 0)
  const denied = result.error instanceof Failure && ['UNAVAILABLE', 'SESSION_EXPIRED', 'ACCOUNT_REQUIRED'].includes(result.error.code)
  if (denied || !result.data || result.data.id !== id) return <Screen title={t('Lični unos')} onBack={back}>
    {result.isPending ? <ListLoading count={1} variant="detail" /> :
      <Retry error={result.error} reload={() => void result.refetch()} />}
  </Screen>
  return <Editor item={result.data} day={day} loading={result.isFetching} error={result.error}
    reload={async () => (await result.refetch()).isSuccess} />
}

type Editing = { source: Scheduled; draft: Draft }
type Dialog = { kind: 'DELETE'; source: Scheduled } | { kind: 'DISCARD' | 'RELOAD' }

function Editor({ item, day, loading, error, reload }: {
  item: Scheduled; day?: string; loading: boolean; error: unknown; reload: () => Promise<boolean>
}) {
  const { t, language } = useLocale()
  const focused = useIsFocused()
  const visit = useVisit()
  const [edits, update] = useState<Editing>()
  const [issue, setIssue] = useState<string>()
  const [prompt, show] = useState<Dialog>()
  const dialog = prompt?.kind
  const action = useCommand()
  const initial = initialDraft(item, day)
  const draft = edits?.draft ?? initial
  const dirty = !!edits
  const stale = (!!edits && !sameRevision(edits.source, item)) || (prompt?.kind === 'DELETE' && !sameRevision(prompt.source, item))
    || (action.error instanceof Failure && action.error.code === 'STALE')
  const refresh = !!stale || !!error
  const chat = useConversation(dialog || refresh || loading ? [] : [item])
  const busy = loading || action.pending || !!chat.pending
  const note = item.entry
  const editable = canEdit(item)
  const leave = () => {
    if (action.pending) return
    if (dirty) show({ kind: 'DISCARD' })
    else back()
  }
  useBack(focused && (dirty || action.pending) ? leave : undefined)
  function change(next: Draft) {
    setIssue(undefined)
    action.clear()
    update(JSON.stringify(initial) === JSON.stringify(next) ? undefined : { source: edits?.source ?? item, draft: next })
  }
  async function submit(remove: boolean) {
    if (refresh || busy || (remove && !note)) return
    const current = visit()
    const result = remove ? { body: removal(item) } : prepare(item, draft)
    if (!result.body) { setIssue('error' in result ? result.error : 'UNAVAILABLE'); return }
    const response = await action.run(remove ? 'schedule.remove' : 'schedule.save', result.body,
      ['schedule.get', 'schedule.list', 'schedule.days', 'alerts.list', 'alerts.unread'])
    if (response && current()) { show(undefined); update(undefined); back() }
  }
  async function retry() {
    if (stale && dirty && dialog !== 'RELOAD') { show({ kind: 'RELOAD' }); return }
    const current = visit()
    if (busy) return
    const loaded = await reload()
    if (!current()) return
    if (!loaded) { show(undefined); return }
    action.clear()
    setIssue(undefined)
    if (stale) update(undefined)
    show(undefined)
  }
  const closePrompt = () => {
    if (action.pending || loading) return
    if (dialog === 'DELETE') action.clear()
    show(undefined)
  }
  const message = stale ? t('Podaci su se promenili. Osvežite prikaz pre potvrde.') :
    problem(t, issue ?? (action.error instanceof Failure ? action.error.code : undefined)) ?? explain(t, error || action.error)
  const retryButton = <LinkButton label={t('Učitajte sačuvane podatke')} onPress={retry} disabled={busy} />
  return <Screen title={t('Lični unos')} wash onBack={leave} keyboard testID="schedule-editor" arrived={!loading && !refresh}
    footer={editable || refresh ? <>
      {!dialog && <Notice text={message} />}
      {refresh ? retryButton : <Button label={t('Sačuvajte')} onPress={() => submit(false)} testID="schedule-save"
        loading={action.pending && !dialog} disabled={busy || (!!note && !dirty)} />}
    </> : undefined}>
    <Reveal style={{ gap: 15 }}>
      <Group>
        <View style={{ paddingVertical: 11 }}><Summary item={item} /></View>
        <Rule />
        <Row art="agreements" label={t('Otvorite dogovor')} disabled={action.pending || !!chat.pending}
          onPress={() => router.push('/dogovor/' + item.id)} />
        {!item.restricted && !!item.person && <>
          <Rule />
          <Row art="chat" label={t('Privatan razgovor')} disabled={busy || refresh} testID="schedule-editor-chat"
            trailing={chat.pending ? <ActivityIndicator size="small" /> : undefined}
            onPress={() => void chat.open(item)} />
          {chat.failure && <Notice text={explain(t, chat.failure.error)} />}
        </>}
      </Group>
      <T tone="detail" muted>{t('Samo vi vidite ovaj unos. Termin dogovora ostaje isti.')}</T>
      {editable || dirty ? <EntryFields item={item} draft={draft} onChange={change}
        disabled={action.pending || refresh} /> : note ? <Group>
        <View style={{ paddingVertical: 13, gap: 8 }}>
          <T tone="action">{note.startsAt
            ? intervalText(note.startsAt, note.endsAt, item.zone, language) : dayText(note.date, language)}</T>
          {!!note.note && <T selectable>{note.note}</T>}
        </View>
      </Group> : <Empty title={t('Dogovor više nije aktivan.')} />}
      {note && <Group>
        <Row icon={TrashIcon} label={t('Obrišite lični unos')} danger disabled={busy || refresh}
          testID="schedule-delete" onPress={() => { action.clear(); setIssue(undefined); show({ kind: 'DELETE', source: item }) }} />
      </Group>}
    </Reveal>
    <Sheet visible={!!dialog} title={dialog === 'DELETE' ? t('Obrišite lični unos') : t('Odbacite izmene?')}
      onClose={closePrompt}>
      <T>{dialog === 'DELETE' ? t('Obrisaćete samo svoju belešku i podsetnik. Dogovor ostaje isti.')
        : t('Izmene još nisu sačuvane.')}</T>
      {dialog === 'DELETE' && <Notice text={message} />}
      {dialog === 'DELETE' && refresh ? retryButton : <Button variant="destructive"
        label={dialog === 'DELETE' ? t('Obrišite') : t('Odbacite izmene')} loading={action.pending}
        disabled={loading} testID="schedule-confirm"
        onPress={dialog === 'DELETE' ? () => submit(true) : dialog === 'RELOAD' ? retry : back} />}
      <LinkButton label={t('Odustanite')} disabled={busy} onPress={closePrompt} />
    </Sheet>
  </Screen>
}
