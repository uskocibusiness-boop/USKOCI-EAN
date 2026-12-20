import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { AppState } from 'react-native'
import { useIsFocused } from 'expo-router'
import { randomUUID } from 'expo-crypto'
import { useInfiniteQuery, useQueryClient } from '@tanstack/react-query'
import { useAccount } from '@/auth/account'
import { backend } from '@/data/client'
import { commit, read } from '@/data/rpc'
import { joinHistory, type Thread } from './models'

// A delayed blur only releases its own marker. Never suppress notifications
// while looking at another conversation or while the app is in the background.
function usePresence(id:string,active:boolean) {
  const { account } = useAccount()
  const owner = account.userId
  useEffect(() => {
    if (!active) return
    const marker = randomUUID()
    let here = true
    let renewing = false
    const same = async () => (await backend().auth.getSession()).data.session?.user.id===owner
    const release = async () => {
      if (await same()) await commit('messages.leave',{id,marker})
    }
    const heartbeat = async () => {
      if (renewing) return
      renewing=true
      try {
        if (await same() && here) {
          await commit('messages.focus',{id,marker})
          if (!here) await release()
        }
      } catch { /* A disconnected client loses its lease after 80 seconds. */ }
      finally { renewing=false }
    }
    void heartbeat()
    const timer=setInterval(() => void heartbeat(),55_000)
    return () => {
      here=false
      clearInterval(timer)
      void release().catch(() => {})
    }
  },[active,id,owner])
}

export function useThread(id:string) {
  const visible=useIsFocused()
  const [foreground,activate] = useState(AppState.currentState==='active')
  useEffect(() => {
    const watch=AppState.addEventListener('change',next => activate(next==='active'))
    return () => watch.remove()
  },[])
  const active=visible && foreground && !!id
  const query=useInfiniteQuery({
    queryKey:['messages.thread',{id}],
    enabled:active, initialPageParam:undefined as number|undefined,
    queryFn:({pageParam,signal})=>read<Thread>('messages.thread',{id,before:pageParam},signal),
    getNextPageParam:last => last.posts.length===40 ? last.posts[last.posts.length-1].position : undefined,
    staleTime:0, gcTime:0,
  })
  const thread=query.data?.pages[0]
  const allowed=active && !!thread && (!query.isError || query.isFetchNextPageError)
  const posts=useMemo(() => joinHistory(query.data?.pages.map(page=>page.posts) ?? []),[query.data])
  const [near,latest] = useState(true)
  const viewed=useRef(0)
  const position=thread?.last?.position ?? 0
  const unread=thread?.unread ?? 0
  usePresence(id,allowed && !!thread?.writable)
  const cache=useQueryClient()
  useEffect(() => {
    if (!allowed || !near || !unread || position<=viewed.current) return
    // Wait for a visible, settled last row. A swipe through a list is not a read.
    const timer=setTimeout(() => {
      viewed.current=position
      void commit('messages.seen',{id,position}).then(() => {
        void cache.invalidateQueries({ queryKey:['messages.list'],refetchType:'none' })
      }).catch(() => { if (viewed.current===position) viewed.current=0 })
    },380)
    return () => clearTimeout(timer)
  },[near,id,position,unread,allowed,cache])
  const reach=useCallback((offset:number) => latest(offset<46),[])
  return { ...query,thread,posts,near,reach,active }
}
