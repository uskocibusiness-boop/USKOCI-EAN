import { useEffect, useMemo, useState } from 'react'
import { interviewJournal } from './journal'
import type { LocalConversation } from './entries'
import type { DraftSummary } from './models'

export type Conversation=DraftSummary & {local?:LocalConversation}

// Only the focused history screen needs the local first lines. Keep the
// server cursor and its cache independent of the device's private entries.
export function useLocalHistory(userId:string,market:DraftSummary['market'],focused:boolean,server:DraftSummary[]) {
  const [history,show]=useState<{user:string;rows:LocalConversation[];failed:boolean}>()
  const [revision,refresh]=useState(0)
  useEffect(()=>{
    if (!focused) { show(undefined);return }
    let current=true
    void Promise.allSettled((['NEED','WORKER'] as const).map(role=>interviewJournal(userId,role).localConversations()))
      .then(groups=>{
        if (current) show({user:userId,rows:groups.flatMap(group=>group.status==='fulfilled'?group.value:[]),
          failed:groups.some(group=>group.status==='rejected')})
      })
    return ()=>{current=false}
  },[userId,focused,revision])
  const visible=focused && history?.user===userId ? history : undefined
  const items=useMemo<Conversation[]>(()=>{
    if (!visible?.rows.length) return server
    const remote=new Set(server.map(item=>item.id))
    const local=visible.rows.filter(item=>!remote.has(item.id)).map((item):Conversation=>({
      id:item.id,role:item.role,market,stage:'EMPTY',resultId:null,version:0,
      title:item.title,updatedAt:new Date(item.at).toISOString(),local:item,
    }))
    return [...local,...server].sort((a,b)=>Date.parse(b.updatedAt)-Date.parse(a.updatedAt))
  },[market,visible,server])
  return {items,failed:visible?.failed,refresh:()=>refresh(value=>value+1)}
}
