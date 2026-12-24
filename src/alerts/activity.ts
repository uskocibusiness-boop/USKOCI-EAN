import { deadlineMillis } from '../jobs/deadline.ts'

// Optional on older servers. The bell groups events independently of chat reads.
export type Activity = {
  unread:number
  threads?:{threadId:string;taskId:string;count:number}[]
  decisions?:{agreementId:string;until:string|null}[]
}

export function messageCounts(data?:Activity) {
  let messages=0
  const byThread=new Map<string,number>()
  const byTask=new Map<string,number>()
  for (const {threadId,taskId,count} of data?.threads??[]) {
    if (!Number.isInteger(count) || count<=0 || byThread.has(threadId)) continue
    byThread.set(threadId,count)
    byTask.set(taskId,(byTask.get(taskId)??0)+count)
    messages+=count
  }
  return {messages,byThread,byTask}
}

export function waitingForMe(data?:Activity,now=Date.now()) {
  let decisions=0, next=Infinity
  for (const {until} of data?.decisions??[]) {
    const expires=deadlineMillis(until)
    if (expires<=now) continue
    decisions++
    next=Math.min(next,expires)
  }
  return {decisions,next}
}

export function countMark(value:number) {
  return value>99?'99+':value>0?String(value):''
}
