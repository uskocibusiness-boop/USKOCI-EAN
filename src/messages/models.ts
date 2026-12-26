import type { Person } from '../account/models.ts'
import type { Reply } from './reply.ts'
import { localeTags, type Language } from '../region/index.ts'

export type Post = {
  id: string; author: Person; mine:boolean; at:string; position:number; durationMs:number|null
  kind:'TEXT'|'MESSAGE_PHOTO'|'MESSAGE_VOICE'; text:string|null; mediaId:string|null
  reply?:Reply
}
export type Conversation = {
  id:string; taskId:string; title:string; restricted?:boolean; owner:boolean; writable:boolean; waitingForOwner?:boolean
  kind:'GROUP'|'AGREEMENT'|'APPLICATION'; partner:Person|null
  applicationId:string|null; agreementId:string|null; last:Post|null
  unread:number; readThrough:number; canOpenTask:boolean; otherReadThrough:number|null
}
export type ApplicationNote = { text:string; at:string }
export type Thread = Conversation & {
  members:(Person & {owner:boolean})[]|null; posts:Post[]; applicationNote?:ApplicationNote
}

// Only the current, fully loaded beginning of this private history can
// supply context. Do not retain another copy when authorization changes.
export function openingNote(id:string,thread:Thread|undefined,oldest:Thread|undefined,more:boolean) {
  if (more || !thread || thread.id!==id || thread.applicationId!==id || !thread.partner?.id ||
      thread.restricted || (thread.kind!=='APPLICATION' && thread.kind!=='AGREEMENT') ||
      oldest?.id!==id || oldest.applicationId!==id || oldest.restricted || oldest.kind!==thread.kind ||
      oldest.owner!==thread.owner || oldest.partner?.id!==thread.partner.id) return
  const note=oldest.applicationNote
  if (typeof note?.text==='string' && note.text.trim() && typeof note.at==='string' && Number.isFinite(Date.parse(note.at)))
    return note
}
export type Outgoing = { kind:'TEXT'; text:string } | { kind:'MESSAGE_PHOTO'|'MESSAGE_VOICE'; mediaId:string }

const formatters = new Map<string, Intl.DateTimeFormat>()
function format(date:Date, language:Language, mode:'clock'|'precise'|'day'|'date') {
  const key=language+'-'+mode
  let formatter=formatters.get(key)
  if (!formatter) {
    formatter=new Intl.DateTimeFormat(localeTags[language],mode==='clock' || mode==='precise' ?
      { hour:'2-digit',minute:'2-digit',hourCycle:'h23',second:mode==='precise'?'2-digit':undefined } :
      { month:'short',day:'numeric',year:mode==='date'?'numeric':undefined })
    formatters.set(key,formatter)
  }
  return formatter.format(date)
}

function sameDay(date:Date, other:Date) {
  return date.getDate()===other.getDate() && date.getMonth()===other.getMonth()
    && date.getFullYear()===other.getFullYear()
}

export function compactTime(iso:string, language:Language, now=new Date()) {
  const date=new Date(iso)
  return format(date,language,sameDay(date,now)?'clock':date.getFullYear()===now.getFullYear()?'day':'date')
}

export function postTime(iso:string, language:Language) {
  return format(new Date(iso),language,'clock')
}

// The report list has no day dividers and can contain several recordings from one minute.
export function reportTime(iso:string, language:Language, now=new Date()) {
  const date=new Date(iso)
  const time=format(date,language,'precise')
  return sameDay(date,now)?time:compactTime(iso,language,now)+' · '+time
}

export function dayLabel(iso:string, language:Language, today:string, yesterday:string, now=new Date()) {
  const date=new Date(iso)
  if (sameDay(date,now)) return today
  const previous=new Date(now)
  previous.setDate(previous.getDate()-1)
  if (sameDay(date,previous)) return yesterday
  return format(date,language,date.getFullYear()===now.getFullYear()?'day':'date')
}

export function delivery(post:Post, group:boolean, readThrough:number|null) {
  if (!post.mine) return null
  return !group && readThrough!=null && readThrough>=post.position ? 'read' : 'sent'
}

// Keep the author and portrait attached to each visual run. A page boundary
// alone does not split two nearby messages once the older page has loaded.
export function grouping(post:Post, older?:Post, newer?:Post, unread=false, nextUnread=false) {
  const date=new Date(post.at)
  const sameRun=(other:Post) => {
    if (post.mine!==other.mine || post.author.id!==other.author.id) return false
    const at=new Date(other.at)
    return sameDay(date,at) && Math.abs(date.getTime()-at.getTime())<=5*60_000
  }
  return {
    day:!older || !sameDay(date,new Date(older.at)),
    start:unread || !older || !sameRun(older),
    end:nextUnread || !newer || !sameRun(newer),
  }
}

// If the beginning of the unread range lies outside our window, defer its
// divider. It must not imply that unread posts on an older page were seen.
export function unreadStart(posts:Post[], since:number, more:boolean) {
  if (!posts.length || (more && posts[posts.length-1].position>since+1)) return
  for (let i=posts.length-1;i>=0;i--) {
    if (!posts[i].mine && posts[i].position>since) return posts[i].id
  }
}

export function needsRefresh(position:number, latest:number) {
  return Number.isSafeInteger(position) && position>latest
}

export function postSelection(posts:Post[], id?:string, direct=false) {
  const post=id && posts.find(row=>row.id===id)
  if (!post) return
  if (post.kind==='MESSAGE_PHOTO' && post.mediaId) return { post, picture:post.mediaId }
  if (!post.mine || direct) return { post, picture:null }
}

export function threadLink(item: Pick<Conversation,'kind'|'id'>) {
  return '/razgovor/' + item.id
}

// A task has at most one group. It exists before the first message and
// may fall on a later inbox page. Never invent a match for a filter.
export function inboxChannels(items:Conversation[],taskId:string|undefined,hasGroup:boolean,filtered:boolean) {
  if (!taskId) return {rows:items,starter:false}
  let group:Conversation|undefined
  const rows=items.filter(item=>{
    if (item.taskId!==taskId) return false
    if (item.kind!=='GROUP') return true
    if (!hasGroup || item.id!==taskId || group) return false
    group=item
    return filtered
  })
  if (group && !filtered) rows.unshift(group)
  return {rows,starter:hasGroup && !filtered && !group}
}

// Only a worker's own embedded agreement can supply a group shortcut.
// Read-only groups can still have history. The group authorizes it afresh.
export function agreementGroup(thread:Conversation,id:string,groupId?:string) {
  if (groupId && thread.taskId===groupId && thread.id===id && thread.applicationId===id
    && thread.agreementId && thread.kind==='AGREEMENT' && !thread.owner && !thread.restricted)
    return '/razgovor/'+groupId
}

export function contextLink(item: Conversation) {
  if (item.agreementId) return '/dogovor/' + item.agreementId
  // A closed application thread can outlive a withdrawal and a new submission.
  // The owner's current queue omits withdrawn rows. Read the applicant's current task afresh.
  if (item.canOpenTask && item.applicationId) {
    if (item.owner && item.writable) return '/zadatak/' + item.taskId + '?tab=applications&applicationId='+item.applicationId
    if (!item.owner && !item.writable && !item.waitingForOwner) return '/zadatak/' + item.taskId + '?from=application'
  }
  if (item.canOpenTask) return '/zadatak/' + item.taskId
}

export function joinHistory(units: Post[][]) {
  const seen = new Set<string>()
  const rows: Post[] = []
  for (const page of units) for (const post of page) {
    if (seen.has(post.id)) continue
    seen.add(post.id)
    rows.push(post)
  }
  return rows.sort((a,b) => b.position-a.position)
}
