import { useRef, useState } from 'react'
import { randomUUID } from 'expo-crypto'
import { useQueryClient } from '@tanstack/react-query'
import { useAccount } from '@/auth/account'
import { invoke } from '@/data/edge'
import { Failure } from '@/data/rpc'
import { useLocale } from '@/i18n'
import type { Job } from '@/jobs/models'
import { issue } from '@/jobs/problem'
import { Button, Field, Notice, T } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { limitFor, normalText, prepare, receiptMatches, refreshTail, writable, type Question, type Submission } from './model'

type Props = {
  job:Job
  question?:Question
  version:number
  visible:boolean
  close:(confirmed?:boolean) => void
}

export function QuestionEditor({ job,question,version,visible,close }:Props) {
  const { t,language } = useLocale()
  const cache = useQueryClient()
  const { account } = useAccount()
  // Session memory only. The request ID survives a dismissed sheet or a lost reply.
  const key = ['question-receipt',account.userId,job.id,question?.id ?? 'ask']
  const [retry,remember] = useState(() => cache.getQueryData<Submission>(key))
  const [text,edit] = useState(retry?.text ?? '')
  const [failure,fail] = useState<unknown>()
  const [busy,setBusy] = useState(false)
  const lock = useRef(false)
  const max = limitFor(question?.id)
  const length = Array.from(normalText(text)).length
  const changed = !retry && (version !== job.version || !writable(job,question) ||
    (failure instanceof Failure && ['STALE','UNAVAILABLE','REQUEST_REUSED'].includes(failure.code)))
  const title = question ? t('Odgovorite na pitanje') : t('Postavite pitanje')
  const dismiss = () => { if (!lock.current) close() }
  const refresh = () => {
    void cache.invalidateQueries({ queryKey:['tasks.get',{ id:job.id }] })
    if (refreshTail(job.questions,question?.id))
      void cache.invalidateQueries({ queryKey:['questions.list',{ taskId:job.id }] })
  }
  async function send() {
    if (!visible || lock.current || changed) return
    const intent = prepare(job,question,text,randomUUID,retry)
    if ('code' in intent) { fail(new Failure(intent.code)); return }
    const { body } = intent
    lock.current = true
    setBusy(true)
    fail(undefined)
    cache.setQueryData(key,body)
    try {
      const received = await invoke('questions',body)
      if (!receiptMatches(body,received)) throw new Failure('NETWORK',true)
      cache.removeQueries({ queryKey:key, exact:true })
      refresh()
      close(true)
    } catch (error) {
      if (!(error instanceof Failure) || error.uncertain || error.code === 'QUESTION_PENDING') remember(body)
      else {
        cache.removeQueries({ queryKey:key, exact:true })
        remember(undefined)
        if (['STALE','UNAVAILABLE','REQUEST_REUSED','DUPLICATE_QUESTION'].includes(error.code)) {
          refresh()
        }
      }
      fail(error)
    } finally {
      lock.current = false
      setBusy(false)
    }
  }
  return <Sheet visible={visible} onClose={dismiss} title={title} testID="public-editor"
    footer={<Button testID="publish-public" label={changed ? t('Pogledajte zadatak') : retry ?
      t('Ponovite isti zahtev') : question ? t('Objavite odgovor') : t('Objavite pitanje')}
      loading={busy} disabled={!changed && (!length || length>max)} onPress={changed ? dismiss : () => void send()} />}>
    {question && <T tone="detail">{question.text}</T>}
    <T tone="detail" muted>{question ?
      t('Odgovor je javan. Pojasnite objavljene uslove bez menjanja cene, mesta ili termina.') :
      t('Pitanje je javno. Izostavite kontakt podatke i tačnu adresu.')}</T>
    <Field testID="public-text" label={question ? t('Vaš odgovor') : t('Vaše pitanje')}
      autoFocus={visible && !retry && !changed} multiline editable={!busy && !retry && !changed}
      value={text} onChangeText={value => { edit(value); fail(undefined) }} style={{maxHeight:180}} />
    <T tone="small" ink={length>max ? color.danger : color.secondary} style={{textAlign:'right'}}>{length} / {max}</T>
    <Notice kind={retry ? 'warning' : 'error'} text={retry ?
      t('Nema potvrde o objavi. Isti zahtev možete bezbedno ponoviti.') :
      changed ? t('Proverite najnovije podatke pre objave.') : issue(failure,t,language)} />
  </Sheet>
}
