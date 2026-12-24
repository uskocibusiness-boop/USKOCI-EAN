import { useCallback, useLayoutEffect, useMemo, useState, useSyncExternalStore } from 'react'
import { StyleSheet, View } from 'react-native'
import { useIsFocused } from 'expo-router'
import { useQueryClient, type QueryClient } from '@tanstack/react-query'
import { useAccount } from '@/auth/account'
import { vault } from '@/data/client'
import { useLocale } from '@/i18n'
import { Button, LinkButton, Notice, Row, T } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import type { Role } from './models'

type Choice = 'manual' | 'assist'
type Status = { choice:Choice|'choose'; saving?:Choice; failed?:Choice|'read' }

// Share revocation with already-mounted conversations. Never put consent
// into a persisted query or derive it from an existing pin or GPS access.
function mapStore(owner:string) {
  const key='map-search.v1.'+owner
  const listeners=new Set<()=>void>()
  let current:Status={choice:'choose'}
  let revision=0
  function update(next:Status) {
    current=next
    listeners.forEach(notify=>notify())
  }
  return {
    snapshot:()=>current,
    subscribe(notify:()=>void) {
      listeners.add(notify)
      return ()=>{listeners.delete(notify)}
    },
    async load() {
      if(current.saving || current.failed==='manual') return
      const check=revision
      try {
        const raw=await vault.getItem(key)
        if(check===revision) update({choice:raw==='assist'||raw==='manual'?raw:'choose'})
      } catch {
        if(check===revision) update({choice:'choose',failed:'read'})
      }
    },
    async select(choice:Choice) {
      if(current.saving) return false
      if(!current.failed && choice===current.choice) return true
      revision++
      // Block all subsequent searches immediately, including while saving.
      update({choice:'manual',saving:choice})
      try {
        await vault.setItem(key,choice)
        update({choice})
        return true
      } catch {
        // A failed opt-out must never reactivate an older grant on refocus.
        if(choice==='manual') await vault.removeItem(key).catch(()=>{})
        update({choice:'manual',failed:choice})
        return false
      }
    },
  }
}
const stores=new WeakMap<QueryClient,{owner:string;store:ReturnType<typeof mapStore>}>()
function onDevice(cache:QueryClient,owner:string) {
  const entry=stores.get(cache)
  if(entry?.owner===owner) return entry.store
  const store=mapStore(owner)
  stores.set(cache,{owner,store})
  return store
}

export function useMapChoice(role: Role) {
  const {account} = useAccount()
  const store=onDevice(useQueryClient(),account.userId)
  const value=useSyncExternalStore(store.subscribe,store.snapshot)
  const focused=useIsFocused() && role==='NEED' && !!account.userId
  const visit=useMemo(()=>({active:focused}),[focused,store])
  const [ready,setReady]=useState<typeof visit>()
  useLayoutEffect(()=>{
    visit.active=focused
    if(!focused) return
    void store.load().then(()=>{if(visit.active) setReady(visit)})
    return ()=>{visit.active=false}
  },[visit,focused,store])
  const canSearch=useCallback(()=>store.snapshot().choice==='assist',[store])
  const select=useCallback(async(enabled:boolean)=>{
    if(!visit.active || ready!==visit) return false
    const choice=enabled?'assist':'manual'
    return await store.select(choice) && visit.active && store.snapshot().choice===choice
  },[visit,ready,store])
  const state=role==='WORKER'?'manual':(!focused || ready!==visit?'loading':value.choice)
  return {state,select,visit,canSearch,saving:value.saving,failed:value.failed,retry:store.load,
    get enabled(){return visit.active && ready===visit && canSearch()}}
}

export function MapNotice() {
  const {t} = useLocale()
  return <View style={s.copy} testID="map-privacy">
    <T tone="detail" muted>{t('Za pretragu šaljemo servisu LocationIQ naziv mesta, adresu ili položaj pina. GPS nije potreban.')}</T>
  </View>
}

export function MapPrivacy() {
  const {t}=useLocale()
  const map=useMapChoice('NEED')
  const [open,show]=useState<typeof map.visit>()
  const disable=map.enabled || map.saving==='manual' || map.failed==='manual'
  const change=async()=>{
    if(await map.select(!disable)) show(undefined)
  }
  return <>
    <Row art="map" label={t('Mesto na mapi')} testID="open-map-permission" onPress={()=>show(map.visit)}
      detail={map.state==='loading' ? undefined : map.failed==='read' ? t('Podaci nisu učitani') :
        map.failed ? t('Izbor nije sačuvan. Pokušajte ponovo.') :
        map.enabled ? t('Automatska pretraga mesta') : t('Ručno biranje mesta')}/>
    <Sheet visible={open===map.visit} title={t('Automatska pretraga mesta')} testID="map-permission" onClose={()=>show(undefined)}>
      {map.state==='loading' ? <T>{t('Učitavanje')}</T> : map.failed==='read' ?
        <><Notice text={t('Podaci nisu učitani')}/><LinkButton label={t('Pokušajte ponovo')} onPress={()=>void map.retry()}/></> :
        <>
          <MapNotice/>
          <T tone="detail" muted style={s.center}>{t('Bez pretrage sami birate mesto. Promena važi za ovaj nalog na ovom uređaju i ne menja potvrđene pinove.')}</T>
          <Notice text={map.failed && t('Izbor nije sačuvan. Pokušajte ponovo.')}/>
          <Button testID={disable?'map-assist-disable':'map-assist-enable'} loading={!!map.saving}
            label={disable?t('Isključite pretragu'):t('Uključite pretragu')} onPress={change}/>
        </>}
    </Sheet>
  </>
}

export function MapChoiceButtons({select,submitting,current}:{select:(enabled:boolean)=>void;submitting?:boolean;current?:Choice}) {
  const {t} = useLocale()
  if (!submitting && current==='assist')
    return <Button testID="map-assist-disable" label={t('Isključite pretragu')} onPress={()=>select(false)}/>
  return <>
    <Button testID="map-assist-enable" label={submitting ? t('Pošaljite i uključite pretragu') : t('Uključite pretragu')} onPress={() => select(true)} />
    {(submitting || !current) && <LinkButton testID="map-assist-manual" style={s.link}
      label={submitting ? t('Pošaljite bez pretrage') : t('Označiću ručno')} onPress={() => select(false)} />}
  </>
}

const s = StyleSheet.create({
  copy:{alignSelf:'stretch'},
  center:{textAlign:'center'},
  link:{alignSelf:'center'},
})
