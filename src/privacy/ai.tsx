import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react'
import { AppState, Keyboard } from 'react-native'
import { useIsFocused } from 'expo-router'
import { useQueryClient, type QueryClient } from '@tanstack/react-query'
import { useAccount } from '@/auth/account'
import { vault } from '@/data/client'
import { useT, type Translator } from '@/i18n'
import { Button, Check, LinkButton, Notice, T } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { aiChoices, type AiScope } from './ai-state.ts'

const choices=new WeakMap<QueryClient,{owner:string;store:ReturnType<typeof aiChoices>}>()
function onDevice(cache:QueryClient,owner:string) {
  const slot=choices.get(cache)
  if (slot?.owner===owner) return slot.store
  const store=aiChoices(vault,owner)
  choices.set(cache,{owner,store})
  return store
}

export function purpose(scope:AiScope,t:Translator) {
  if (scope==='assistant') return t('AI pomoćnik')
  if (scope==='voice') return t('Diktiranje')
  if (scope==='photos') return t('Fotografije uz zadatak')
  return t('Javna pitanja i odgovori')
}

function explain(scope:AiScope,t:Translator) {
  if (scope==='assistant') return t('Za pripremu zadatka ili radnog profila Google Gemini prima vašu poruku, priložene slike i potrebne podatke iz nacrta. U okviru vaših dozvola može dobiti i ceo dosadašnji tekst ovog razgovora. Vi potvrđujete objavu.')
  if (scope==='voice') return t('Google Gemini prima i prepisuje vaš glas dok govorite. Otkazivanje zaustavlja dalji prenos zvuka.')
  if (scope==='photos') return t('Google Gemini proverava da li su fotografije koje izaberete prikladne za objavu uz zadatak.')
  return t('Google Gemini po potrebi proverava javno pitanje i odgovor uz uslove zadatka.')
}

type Visit = { active:boolean }
type Option = { label:string; detail:string }
type Intent = {
  visit:Visit; scope:AiScope; proceed:(selected?:boolean)=>void
  option?:Option; selected?:boolean; approved?:boolean; declineService?:()=>void
}

export function useAiChoice(enabled=true) {
  const t=useT()
  const {account}=useAccount()
  const cache=useQueryClient()
  const store=onDevice(cache,account.userId)
  const state=useSyncExternalStore(store.subscribe,store.snapshot)
  const focused=useIsFocused() && enabled
  const visit=useMemo<Visit>(()=>({active:focused}),[focused,store])
  const intent=useRef<Intent|undefined>(undefined)
  const generation=useRef(0)
  const [prompt,show]=useState<AiScope>()
  const [checked,setChecked]=useState(false)
  const cancel=useCallback(()=>{
    generation.current++
    intent.current?.declineService?.()
    intent.current=undefined
    show(undefined)
  },[])
  useLayoutEffect(()=>{
    visit.active=focused
    cancel()
    if (!focused) return
    const subscription=AppState.addEventListener('change',next=>{ if (next!=='active') cancel() })
    return ()=>{visit.active=false;intent.current?.declineService?.();intent.current=undefined;subscription.remove()}
  },[visit,focused,cancel])
  useEffect(()=>{ if (focused) void store.load() },[focused,store])

  // This check is live even from a picker or a previous render. It does not
  // capture a copy of a grant that another screen might just have revoked.
  const isAllowed=useCallback((scope:AiScope)=>visit.active && store.allowed(scope),[visit,store])
  // A deliberate send can finish while another screen is in front. Recheck
  // this device's current choice without binding the draft to screen focus.
  const canSend=useCallback(()=>store.allowed('assistant'),[store])
  const request=useCallback((scope:AiScope,proceed:Intent['proceed'],option?:Option,declineService?:()=>void)=>{
    if (!visit.active || AppState.currentState!=='active' || intent.current || !store.snapshot().ready) return declineService?.()
    if (store.allowed(scope)) return proceed()
    Keyboard.dismiss()
    setChecked(false)
    intent.current={visit,scope,proceed,option,declineService}
    show(scope)
  },[visit,store])

  // Capture the initiating visit, not a copy of its grant. Closing the
  // sheet or losing focus must release the pending save without sending.
  function serviceApproval() {
    const seen=generation.current
    const current=()=>visit.active && seen===generation.current && AppState.currentState==='active'
    const allowed=()=>current() && isAllowed('assistant')
    return ()=>new Promise<(() => boolean)|undefined>(resolve=>{
      if (!current()) return resolve(undefined)
      request('assistant',()=>resolve(allowed),undefined,()=>resolve(undefined))
    })
  }

  async function approve() {
    const ticket=intent.current
    if (!ticket || ticket.visit!==visit || ticket.approved || ticket.scope!==prompt) return
    const current=()=>visit.active && ticket===intent.current && AppState.currentState==='active'
    if (!await store.change(ticket.scope,true,current)) return
    if (intent.current!==ticket || !isAllowed(ticket.scope)) return
    ticket.selected=ticket.option ? checked : undefined
    ticket.approved=true
    show(undefined)
  }
  useEffect(()=>{
    const ticket=intent.current
    if (prompt || !ticket?.approved || ticket.visit!==visit) return
    // Commit the removal of the sheet before another sheet or the OS picker.
    const frame=requestAnimationFrame(()=>{
      if (intent.current!==ticket) return
      intent.current=undefined
      if (isAllowed(ticket.scope) && AppState.currentState==='active') ticket.proceed(ticket.selected)
      else ticket.declineService?.()
    })
    return ()=>cancelAnimationFrame(frame)
  },[prompt,visit,isAllowed])

  const failed=state.failed ? t('Izbor nije sačuvan. Pokušajte ponovo.') : undefined
  const option=intent.current?.option
  const dialog=prompt && focused ? <Sheet title={purpose(prompt,t)} visible onClose={cancel}
    testID="ai-permission" footer={<>
      <Button label={prompt==='assistant' ? t('Dozvolite i pošaljite') : t('Dozvolite')}
        testID="ai-allow" loading={state.busy} onPress={()=>void approve()}/>
      <LinkButton label={t('Odustanite')} testID="ai-cancel" onPress={cancel}/>
    </>}>
    {intent.current?.declineService && <T>{t('Spisak usluga se promenio. Google Gemini može da proveri predloženi naziv usluge i način rada pre čuvanja.')}</T>}
    <T>{prompt==='voice' && !store.allowed('assistant')
      ? t('Dozvola važi za diktiranje i AI pomoćnika. Google Gemini uživo prima i prepisuje vaš glas. Otkazivanje prekida prenos zvuka. Za zadatak ili radni profil prima poruku koju pošaljete, priložene slike i potrebne podatke iz nacrta. U okviru vaših dozvola može dobiti i ceo dosadašnji tekst ovog razgovora.')
      : explain(prompt,t)}</T>
    {option && <Check checked={checked} onChange={setChecked} label={option.label}
      disabled={state.busy} testID="ai-optional"/>}
    {option && checked && <T tone="detail" muted>{option.detail}</T>}
    <T muted tone="detail">{t('Izbor možete promeniti u podešavanjima privatnosti.')}</T>
    <Notice text={failed}/>
  </Sheet> : null

  return {
    ready:state.ready,busy:state.busy,failed,dialog,request,cancel,isAllowed,serviceApproval,canSend,pendingAssistant:store.pendingAssistant,
    questionNotice:explain('questions',t),
    async allowQuestion() {
      const seen=generation.current
      const current=()=>visit.active && generation.current===seen && AppState.currentState==='active'
      return await store.change('questions',true,current) && current() && isAllowed('questions')
    },
    grants:state.grants,
    revoke:(scope:AiScope)=>{ if (visit.active) void store.change(scope,false) },
    retry:store.load,
  }
}
