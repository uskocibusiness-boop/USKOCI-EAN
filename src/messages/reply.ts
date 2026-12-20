import type { Outgoing, Post } from './models.ts'

export type LinkedPost = Pick<Post,'id'|'position'|'kind'|'mine'|'mediaId'|'durationMs'|'text'> & {available:true}
export type Reply = LinkedPost | {available:false}
export type Original = {available:true; post:Post} | {available:false}

// The composer keeps the identity only. Resolve content and author from
// current authorized rows each time, never from a saved preview.
export type ReplyTarget = Pick<Post,'id'|'position'|'kind'|'mediaId'> & {via?:string}
export function targetFor(post:Post,via?:string):ReplyTarget {
  return {id:post.id,position:post.position,kind:post.kind,mediaId:post.mediaId,via}
}

export function sameOriginal(target:ReplyTarget, post?:ReplyTarget) {
  return !!post && target.id===post.id && target.position===post.position
    && target.kind===post.kind && target.mediaId===post.mediaId
}

export function resolveReply(posts:Post[], target:ReplyTarget|undefined, direct:boolean):Reply|undefined {
  if (!target) return
  const missing={available:false} as const
  if (!direct) return missing
  const source=posts.find(p=>p.id===target.id)
  if (target.via) {
    const preview=posts.find(p=>p.id===target.via)?.reply
    if (!preview?.available || !sameOriginal(target,preview)) return missing
    if (!source) return preview
  }
  if (!source || !sameOriginal(target,source) || (source.kind!=='TEXT' && !source.mediaId)) return missing
  const {id,position,kind,mine,mediaId,durationMs,text}=source
  return {available:true,id,position,kind,mine,mediaId,durationMs,text}
}

export function replyPayload(id:string, outgoing:Outgoing, reply?:Reply) {
  if (reply && !reply.available) return
  return reply ? {id,...outgoing,replyTo:reply.id} : {id,...outgoing}
}

export function originalPost(link:Reply|undefined, response?:Original) {
  if (!link?.available || !response?.available || !sameOriginal(link,response.post)) return
  return response.post
}

export function voiceTime(durationMs:number|null) {
  if (!durationMs || durationMs<0 || !Number.isFinite(durationMs)) return ''
  const seconds=Math.ceil(durationMs/1000)
  return Math.floor(seconds/60)+':'+String(seconds%60).padStart(2,'0')
}
