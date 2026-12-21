import { Fragment, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { FlagIcon } from '@/ui/icons'
import { Portrait } from '@/account/shared'
import type { Person } from '@/account/models'
import { usePages } from '@/data/pages'
import { Failure } from '@/data/rpc'
import { useLocale } from '@/i18n'
import type { Job } from '@/jobs/models'
import { issue } from '@/jobs/problem'
import { formatDateTime } from '@/region'
import { IconButton, LinkButton, Notice, T } from '@/ui/controls'
import { ListLoading } from '@/ui/loading'
import { Rule } from '@/ui/page'
import { color } from '@/ui/theme'
import { QuestionEditor } from './editor'
import { questionCursor, questionRows, writable, type Question } from './model'

function Post({ person,zone,at,text,answer,report }: {
  person:Person; zone:string; at:string; text:string; answer?:boolean; report?:() => void
}) {
  const { t,language } = useLocale()
  const name = person.name || t('Bivši korisnik')
  return <View style={answer && s.response}>
    <View style={s.line}>
      <Portrait name={name} avatarId={person.avatarId} size={answer ? 28 : 34} />
      <View style={{ flex:1,gap:2 }}>
        <T tone="action">{name}</T>
        {answer && <T tone="label" ink={color.green}>{t('Autor zadatka')}</T>}
        <T muted tone="small">{formatDateTime(at,zone,language)}</T>
      </View>
      {report && <IconButton plain icon={FlagIcon} ink={color.secondary} size={19} onPress={report}
        label={answer ? t('Prijavite odgovor') : t('Prijavite pitanje')} />}
    </View>
    <T style={{marginTop:7}}>{text}</T>
  </View>
}

function Questions({ job }: { job:Job }) {
  const { t,language } = useLocale()
  const focused = useIsFocused()
  const [limit,show] = useState(3)
  const [target,select] = useState<{id?:string;version:number}>()
  const [posted,confirm] = useState<'question'|'answer'>()
  const cursor = questionCursor(job.questions,limit)
  const enabled = cursor !== null
  const page = usePages<Question>('questions.list',{taskId:job.id,...cursor},last => ({before:last.at}),
    {enabled,staleTime:0})
  if (!focused) return null
  const denied = enabled && page.error instanceof Failure && !page.error.uncertain && page.error.code !== 'NETWORK'
  const items = denied ? [] : questionRows(job.id,job.questions,enabled ? page.items : [])
  const hasMore = limit < items.length || (enabled ? page.hasNextPage : job.questions?.length === 25)
  const selected = target?.id ? items.find(q => q.id === target.id) : undefined
  const open = (id?:string) => { confirm(undefined); select({ id, version:job.version }) }
  const more = () => {
    if (enabled && limit + 5 > items.length) page.more()
    show(count => count + 5)
  }
  return <View testID="public-questions" style={{ gap:14 }}>
    <View style={s.heading}>
      <T tone="section" accessibilityRole="header" style={s.headingText}>{t('Pitanja i odgovori')}</T>
      {!denied && writable(job) && <LinkButton label={t('Postavite pitanje')} style={s.headingText} testID="ask-question" onPress={() => open()} />}
    </View>
    {posted && <Notice kind="info" text={posted==='answer' ? t('Odgovor je objavljen.') : t('Pitanje je objavljeno.')} />}
    {enabled && page.isPending && !page.isPaused && !items.length && <ListLoading count={1} variant="messages"/>}
    {(!enabled || (!page.isPending && !page.isError)) && !items.length && <T muted>{t('Još nema pitanja.')}</T>}
    {items.slice(0,limit).map((q,i) => <Fragment key={q.id}>
      {i>0 && <Rule/>}
      <View style={{ gap:9 }}>
        <Post person={q.author} at={q.at} zone={job.zone} text={q.text}
          report={q.mine ? undefined : () => router.push('/podrska?questionId='+q.id)}/>
        {q.answer && q.answeredAt ? <Post person={job.owner} text={q.answer} at={q.answeredAt} zone={job.zone} answer
          report={job.mine ? undefined : () => router.push('/podrska?answerId='+q.id)}/> :
          writable(job,q) && <LinkButton label={t('Odgovorite')} onPress={() => open(q.id)} testID={'answer-question-'+i} />}
      </View>
    </Fragment>)}
    {enabled && (page.isError || page.isPaused) ? <View>
      <T muted tone="detail" accessibilityLiveRegion="polite">{issue(page.error,t,language) ?? t('Podaci nisu učitani')}</T>
      <LinkButton label={t('Pokušajte ponovo')} disabled={page.isFetching}
        onPress={() => { if (page.isFetchNextPageError) void page.fetchNextPage(); else void page.refetch() }}/>
    </View> : (hasMore || (enabled && page.isFetching && items.length > 0)) && <LinkButton label={enabled && (page.isFetchingNextPage || page.isPending) ?
      t('Učitavanje') : t('Prikažite još')} onPress={more} disabled={enabled && page.isFetching} testID="more-questions"/>}
    {target && (!target.id || selected) && !denied && <QuestionEditor job={job} visible={focused}
      question={selected} key={target.id ?? 'ask'} version={target.version} close={success => {
        if (success) confirm(target.id ? 'answer' : 'question')
        select(undefined)
      }}/>}
  </View>
}

export function PublicQuestions({ job }: { job:Job }) {
  return <Questions key={job.id} job={job}/>
}

const s = StyleSheet.create({
  headingText:{ maxWidth:'100%',flexShrink:1 },
  heading:{ flexDirection:'row',alignItems:'center',justifyContent:'space-between',flexWrap:'wrap',columnGap:12 },
  line:{ flexDirection:'row',alignItems:'center',gap:10 },
  response:{ marginLeft:16,paddingLeft:14,borderLeftWidth:2,borderLeftColor:color.line,marginTop:6 },
})
