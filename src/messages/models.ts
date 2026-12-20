import type { Person } from '../account/models.ts'
import { localeTags, type Language } from '../region/index.ts'

export type Post = {
  id: string; author: Person; mine:boolean; at:string; position:number; durationMs:number|null
  kind:'TEXT'|'MESSAGE_PHOTO'|'MESSAGE_VOICE'; text:string|null; mediaId:string|null
}
export type Conversation = {
  id:string; taskId:string; title:string; owner:boolean; writable:boolean
  kind:'GROUP'|'AGREEMENT'|'APPLICATION'; partner:Person|null
  applicationId:string|null; agreementId:string|null; last:Post|null
  unread:number; readThrough:number; canOpenTask:boolean; otherReadThrough:number|null
}
export type Thread = Conversation & { members:(Person & {owner:boolean})[]|null; posts:Post[] }
export type Outgoing = { kind:'TEXT'; text:string } | { kind:'MESSAGE_PHOTO'|'MESSAGE_VOICE'; mediaId:string }

export function compactTime(iso:string, language:Language, now = new Date()) {
  const date = new Date(iso)
  const today = date.toDateString() === now.toDateString()
  return new Intl.DateTimeFormat(localeTags[language],today ?
    { hour:'2-digit',minute:'2-digit',hourCycle:'h23' } :
    { month:'short',day:'numeric',year:date.getFullYear()===now.getFullYear()?undefined:'numeric' }).format(date)
}

export function threadLink(item: Pick<Conversation,'kind'|'id'>) {
  return '/razgovor/' + item.id
}
export function contextLink(item: Conversation) {
  if (item.agreementId) return '/dogovor/' + item.agreementId
  if (item.owner && item.applicationId) return '/zadatak/' + item.taskId + '?tab=applications&applicationId='+item.applicationId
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
