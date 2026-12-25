import { Fragment, useRef, useState, type ComponentRef, type RefObject } from 'react'
import { type ScrollView, StyleSheet, View } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { FlagIcon } from '@/ui/icons'
import { usePages } from '@/data/pages'
import { useRead } from '@/data/requests'
import { Failure } from '@/data/rpc'
import { useLocale } from '@/i18n'
import type { Job } from '@/jobs/models'
import { issue } from '@/jobs/problem'
import { formatDateTime } from '@/region'
import { IconButton, LinkButton, Notice, T } from '@/ui/controls'
import { ListLoading } from '@/ui/loading'
import { Rule } from '@/ui/page'
import { Arrival } from '@/ui/arrival'
import { color } from '@/ui/theme'
import { QuestionEditor } from './editor'
import { questionCursor, questionRows, writable, type Question } from './model'

function Post({ mine,zone,at,text,answer,sent,report }: {
  mine?:boolean; zone:string; at:string; text:string; answer?:boolean; sent?:boolean; report?:() => void
}) {
  const { t,language } = useLocale()
  return <View style={answer && s.response}>
    <View style={s.line}>
      <View style={s.meta}>
        <T tone="label" ink={answer ? color.green : color.ink} accessibilityLiveRegion={sent?'polite':undefined}>
          {sent ? t('Odgovor je objavljen.') : answer ? t('Autor zadatka') : mine ? t('Vaše pitanje') : t('Javno pitanje')}
        </T>
        <T muted tone="small">{formatDateTime(at,zone,language)}</T>
      </View>
      {report && <IconButton plain icon={FlagIcon} ink={color.secondary} size={19} onPress={report}
        label={answer ? t('Prijavite odgovor') : t('Prijavite pitanje')} />}
    </View>
    <T style={{marginTop:7}}>{text}</T>
  </View>
}

type Props = { job:Job; focusId?:string; scrollRef?:RefObject<ComponentRef<typeof ScrollView>|null> }

function Questions({ job,focusId,scrollRef }: Props) {
  const { t,language } = useLocale()
  const focused = useIsFocused()
  const [limit,show] = useState(3)
  const [target,select] = useState<{id?:string;version:number}>()
  const [posted,confirm] = useState<{answerTo?:string}>()
  const marker = useRef<ComponentRef<typeof View>>(null)
  const positioned = useRef<string | undefined>(undefined)
  const cursor = questionCursor(job.questions,limit)
  const enabled = cursor !== null
  const page = usePages<Question>('questions.list',{taskId:job.id,...cursor},last => ({before:last.at}),
    {enabled,staleTime:0})
  // Older alerts can point past the 25 rows embedded in tasks.get. One lookup
  // is enough, even if a moderator has since removed the question.
  const lookup = !!focusId && (!job.questions || (job.questions.length===25 && !job.questions.some(q=>q.id===focusId)))
  const linked = useRead<Question[]>('questions.list',{taskId:job.id,questionId:focusId},focused && lookup,0)
  if (!focused) return null
  const failed = lookup && (linked.isError || linked.isPaused)
  const waiting = lookup && !failed && !linked.isFetchedAfterMount
  const error = failed ? linked.error : enabled && page.error
  const denied = error instanceof Failure && !error.uncertain && error.code !== 'NETWORK'
  // A legacy server may ignore questionId and return an ordinary page.
  const match = lookup && !waiting && !failed
    ? linked.data?.find(q=>q.id===focusId && q.taskId===job.id) : undefined
  const first = match ? [match,...job.questions??[]] : job.questions
  // A cached page must never restore a question absent from the direct read.
  // Older servers can return an ordinary first page instead. Only accept
  // the target from a freshly loaded page in that compatibility path.
  const legacyPage = !waiting && !failed && !!linked.data?.length &&
    page.isFetchedAfterMount && !page.isError && !page.isPaused
  const tail = !enabled ? [] : lookup && !match && !legacyPage
    ? page.items.filter(q=>q.id!==focusId) : page.items
  const items = denied ? [] : questionRows(job.id,first,tail)
  const index = focusId ? items.findIndex(q=>q.id===focusId) : -1
  const count = Math.max(limit,index+1)
  const hasMore = count < items.length || (enabled ? page.hasNextPage : job.questions?.length === 25)
  const seeking = !!focusId && index<0

  // Measure in the full overview, including any photos, description and map.
  function reveal() {
    // Sending a reply can grow the last row below the fold. Anchor it once
    // after the answer arrives, without jumping on the earlier receipt alone.
    const answerKey = 'answer-'+focusId
    const replied = posted?.answerTo === focusId && items[index]?.answer
    const key = seeking ? 'notice' : (replied || positioned.current === answerKey) ? answerKey : focusId
    const row=marker.current, view=scrollRef?.current
    const content=view?.getInnerViewRef()
    if (positioned.current===key || !view || !row || !content) return
    row.measureLayout(content,(_x,y)=>{
      if (positioned.current===key || row!==marker.current || view!==scrollRef?.current) return
      positioned.current=key
      view.scrollTo({y:Math.max(0,y-12),animated:false})
    })
  }
  const anchor = {ref:marker,onLayout:reveal,collapsable:false}
  const missing = seeking && !waiting && !failed && !(enabled && (page.isPending || page.isPaused || page.isError))
  const sentTo = job.mine ? posted?.answerTo : undefined
  const selected = target?.id ? items.find(q => q.id === target.id) : undefined
  const open = (id?:string) => { confirm(undefined); select({ id, version:job.version }) }
  const more = () => {
    if (enabled && count + 5 > items.length) page.more()
    show(count + 5)
  }
  return <View testID="public-questions" style={{ gap:14 }}>
    <View style={s.heading}>
      <T tone="section" accessibilityRole="header" style={s.headingText}>{t('Pitanja i odgovori')}</T>
      {!denied && writable(job) && <LinkButton label={t('Postavite pitanje')} style={s.headingText} testID="ask-question" onPress={() => open()} />}
    </View>
    {posted && !posted.answerTo && <Notice kind="info" text={t('Pitanje je objavljeno.')} />}
    {(waiting || (enabled && page.isPending && !page.isPaused && !items.length)) && <ListLoading count={1} variant="messages"/>}
    {missing && <View {...anchor}><Notice kind="info" text={t('Ovaj sadržaj više nije dostupan.')}/></View>}
    {!waiting && !failed && !missing && (!enabled || (!page.isPending && !page.isError)) && !items.length && <T muted>{t('Još nema pitanja.')}</T>}
    {items.slice(0,count).map((q,i) => <Fragment key={q.id}>
      {i>0 && <Rule/>}
      <View {...(i===index ? anchor : {})} testID={i===index?'linked-question':undefined}
        style={[{gap:9},i===index && s.linked]}>
        {i===index && <Arrival/>}
        <Post mine={q.mine} at={q.at} zone={job.zone} text={q.text}
          report={q.mine ? undefined : () => router.push('/podrska?questionId='+q.id)}/>
        {q.answer && q.answeredAt ? <Post text={q.answer} at={q.answeredAt} zone={job.zone} answer sent={sentTo===q.id}
          report={job.mine ? undefined : () => router.push('/podrska?answerId='+q.id)}/> :
          sentTo===q.id ? <T tone="label" ink={color.green} accessibilityLiveRegion="polite">{t('Odgovor je objavljen.')}</T> :
          writable(job,q) && <LinkButton label={t('Odgovorite')} onPress={() => open(q.id)} testID={'answer-question-'+i} />}
      </View>
    </Fragment>)}
    {failed || (enabled && (page.isError || page.isPaused)) ? <View {...(seeking ? anchor : {})}>
      <T muted tone="detail" accessibilityLiveRegion="polite">{issue(failed ? linked.error : page.error,t,language) ?? t('Podaci nisu učitani')}</T>
      <LinkButton label={t('Pokušajte ponovo')} disabled={failed ? linked.isFetching : page.isFetching}
        onPress={() => {
          if (failed) void linked.refetch()
          else if (page.isFetchNextPageError) void page.fetchNextPage()
          else void page.refetch()
        }}/>
    </View> : (hasMore || (enabled && page.isFetching && items.length > 0)) && <LinkButton label={enabled && (page.isFetchingNextPage || page.isPending) ?
      t('Učitavanje') : t('Prikažite još')} onPress={more} disabled={enabled && page.isFetching} testID="more-questions"/>}
    {target && (!target.id || selected) && !denied && <QuestionEditor job={job} visible={focused}
      question={selected} key={target.id ?? 'ask'} version={target.version} close={success => {
        if (success) confirm({answerTo:target.id})
        select(undefined)
      }}/>}
  </View>
}

export function PublicQuestions(props:Props) {
  return <Questions key={props.job.id} {...props}/>
}

const s = StyleSheet.create({
  linked:{ borderLeftWidth:3,borderLeftColor:color.green,paddingLeft:12 },
  headingText:{ maxWidth:'100%',flexShrink:1 },
  heading:{ flexDirection:'row',alignItems:'center',justifyContent:'space-between',flexWrap:'wrap',columnGap:12 },
  line:{ flexDirection:'row',alignItems:'center',gap:10 },
  meta:{ flex:1,flexDirection:'row',flexWrap:'wrap',alignItems:'center',columnGap:9,rowGap:2 },
  response:{ marginLeft:16,paddingLeft:14,borderLeftWidth:2,borderLeftColor:color.line,marginTop:6 },
})
