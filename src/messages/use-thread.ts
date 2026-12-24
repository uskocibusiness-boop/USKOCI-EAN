import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { AppState, Platform, type FlatListProps } from 'react-native'
import { useIsFocused } from 'expo-router'
import { randomUUID } from 'expo-crypto'
import { useInfiniteQuery, useQueryClient } from '@tanstack/react-query'
import { useAccount } from '@/auth/account'
import { canMarkRead, chatPresence } from '@/alerts/presence'
import { authorizeAccount } from '@/data/account-action'
import { backend } from '@/data/client'
import { read, type Params } from '@/data/rpc'
import { joinHistory, needsRefresh, openingNote, unreadStart, type Post, type Thread } from './models'
import { failedRead, followLatest, readHistoryPage, ReadReceipts, releaseHistory, roomActivity } from './refresh'

// A delayed auth refresh or a change of account must never send a read
// receipt on somebody else's session. These ephemeral writes may expire.
async function update(owner:string, active:()=>boolean, op:'messages.focus'|'messages.leave'|'messages.seen', body:Params) {
  const client = backend()
  const { data,error } = await client.auth.getSession()
  if (error) return
  const request = authorizeAccount(data.session,{ userId:owner, active },() =>
    client.rpc('uskoci_commit',{ op, body, request_id:randomUUID() }))
  if (!request) return
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(),5000)
  try {
    const reply = await request.abortSignal(controller.signal)
    if (!reply.error && reply.data?.id === body.id) return reply.data as { id:string; renewed?:boolean }
  } finally { clearTimeout(timer) }
}

// A delayed blur or renewal only affects this marker. The server also
// expires the lease if the app closes before it can release the marker.
function usePresence(owner:string,id:string,active:boolean) {
  useEffect(() => {
    if (!active) return
    const marker = randomUUID()
    const visit = { owner,thread:id,marker }
    const exit = chatPresence.enter(visit)
    const here = () => chatPresence.isCurrent(visit) && AppState.currentState==='active'
    let registered = false
    let busy = false
    let timer: ReturnType<typeof setTimeout>
    const release = () => update(owner,() => true,'messages.leave',{id,marker})
    const heartbeat = async () => {
      if (busy || !here()) return
      busy = true
      try {
        const result = await update(owner,here,'messages.focus',{id,marker,renew:registered})
        if (!here()) { await release(); return }
        if (result?.renewed===false) return
        registered = !!result || registered
        timer = setTimeout(() => void keep(),result ? 55_000 : 8000)
      } catch {
        if (here()) timer = setTimeout(() => void keep(),8000)
      } finally { busy = false }
    }
    const keep = () => chatPresence.start(visit,heartbeat)
    void keep()
    return () => {
      exit()
      clearTimeout(timer)
      if (!busy) void release().catch(() => {})
    }
  },[active,id,owner])
}

export function useThread(id:string,covered=false,pinned=false) {
  const { account } = useAccount()
  const owner = account.userId
  const focused = useIsFocused()
  const [foreground,activate] = useState(AppState.currentState==='active')
  const [windowFocused,focus] = useState(true)
  useEffect(() => {
    const watch=AppState.addEventListener('change',next => activate(next==='active'))
    // Pulling down the Android notification panel can obscure a chat while
    // AppState still reports the app as active.
    const blur=Platform.OS==='android' ? AppState.addEventListener('blur',() => focus(false)) : null
    const resume=Platform.OS==='android' ? AppState.addEventListener('focus',() => focus(true)) : null
    return () => { watch.remove(); blur?.remove(); resume?.remove() }
  },[])
  const {enabled,active}=roomActivity(id,focused,foreground,windowFocused)
  const atLatest=useRef(true)
  const query=useInfiniteQuery({
    queryKey:['messages.thread',{id}],
    enabled, initialPageParam:undefined as number|undefined,
    queryFn:({client,pageParam,signal})=>readHistoryPage(client,id,pageParam,atLatest.current,
      before=>read<Thread>('messages.thread',{id,before},signal)),
    getNextPageParam:last => last.posts.length===40 ? last.posts[last.posts.length-1].position : undefined,
    staleTime:0, gcTime:0,
  })
  const data=failedRead(query)?undefined:query.data
  const thread=data?.pages[0]
  const note=openingNote(id,thread,data?.pages.at(-1),query.hasNextPage || query.isFetchNextPageError)
  const allowed=active && thread?.id===id
  const posts=useMemo(() => joinHistory(data?.pages.map(page=>page.posts) ?? []),[data])
  const [near,latest] = useState(true)
  const leftLatest=useRef(false)
  const visible=useRef<string|undefined>(undefined)
  const [visibleId,show] = useState<string>()
  const receipts=useMemo(()=>new ReadReceipts(),[owner,id])
  const [retry,again]=useState(0)
  const empty=posts.length===0
  useEffect(() => {
    // A failed read or removal of all visible rows unmounts the list. A
    // fresh list starts at offset zero with no previous visibility evidence.
    if (!empty) return
    atLatest.current=true
    leftLatest.current=false
    visible.current=undefined
    show(undefined)
    latest(true)
  },[owner,id,empty])
  const position=thread?.last?.position ?? 0
  const lastId=thread?.last?.id
  const firstId=posts[0]?.id
  const unread=thread?.unread ?? 0
  const [opening,setOpening]=useState<{ since:number; count:number }>()
  useEffect(() => {
    if (allowed && thread && !opening && !query.isRefetching) {
      setOpening({since:thread.readThrough,count:thread.unread})
    }
  },[allowed,thread,opening,query.isRefetching])
  const unreadId=opening?.count ? unreadStart(posts,opening.since,query.hasNextPage) : undefined
  usePresence(owner,id,allowed && !covered)
  const cache=useQueryClient()
  const [expected,expect]=useState(0)
  const sent=useCallback((receipt:number) => expect(last=>Math.max(last,receipt)),[])
  useEffect(() => {
    if (!active || query.isFetching || !expected) return
    if (!allowed || !needsRefresh(expected,position)) { expect(0); return }
    // Realtime already invalidates this room for the author. A lost signal
    // still gets exactly one catch-up read after the current fetch settles.
    const timer=setTimeout(() => {
      expect(0)
      void cache.invalidateQueries({queryKey:['messages.thread',{id}]},{cancelRefetch:false})
    },320)
    return () => clearTimeout(timer)
  },[expected,position,active,allowed,query.isFetching,id,cache])
  useEffect(() => {
    if (!allowed || !near || !atLatest.current || !data || query.isFetching || covered) return
    if (followLatest(cache,id,data)) { leftLatest.current=false; return }
    if (pinned || query.isError) return
    if (data.pages.length<2 || (!leftLatest.current && !expected)) return
    const release=()=>{
      if (atLatest.current && releaseHistory(cache,id,data)) leftLatest.current=false
    }
    // Sending deliberately returns to the latest page. Release old pages
    // before the author's signal or catch-up read can fetch the whole thread.
    // Scrolling alone still allows time to return to a previous anchor.
    if (expected) { release(); return }
    const timer=setTimeout(release,1400)
    return () => clearTimeout(timer)
  },[id,near,allowed,covered,pinned,cache,query.isFetching,query.isError,data,expected])
  useEffect(() => {
    let current=true
    let timer: ReturnType<typeof setTimeout>
    const settled = () => current && chatPresence.showing(owner,id) && canMarkRead({
      active:allowed && !query.isRefetching && AppState.currentState==='active',focused,covered,near,visibleId,
      lastId,firstId,position,unread,confirmed:receipts.confirmed,
    })
    if (!settled()) return
    // A swipe through the newest row does not count as a read.
    timer=setTimeout(() => {
      if (!settled()) return
      void receipts.write(position,async()=>{
        if (!settled() || !await update(owner,settled,'messages.seen',{id,position})) return false
        void cache.invalidateQueries({ predicate: q =>
          ['messages.list','alerts.unread','alerts.list'].includes(String(q.queryKey[0]))
        },{cancelRefetch:false})
        return true
      }).then(saved=>{
        if (current && !saved) timer=setTimeout(() => again(n => n+1),8000)
      })
    },380)
    return () => { current=false;clearTimeout(timer) }
  },[owner,id,near,position,lastId,firstId,visibleId,unread,allowed,focused,covered,cache,retry,receipts,query.isRefetching])
  const reach=useCallback((offset:number) => {
    const next=offset<46
    if (next===atLatest.current) return
    atLatest.current=next
    if (!next) leftLatest.current=true
    latest(next)
  },[])
  const onViewableItemsChanged=useCallback<NonNullable<FlatListProps<Post>['onViewableItemsChanged']>>(({viewableItems}) => {
    const top=viewableItems.find(v => v.index===0 && v.isViewable)?.item.id
    if (top!==visible.current) { visible.current=top; show(top) }
  },[])
  return { ...query,thread,posts,note,near,reach,active,enabled,unreadId,sent,onViewableItemsChanged }
}
