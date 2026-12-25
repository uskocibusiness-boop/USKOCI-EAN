import { useEffect, useRef, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { useQueryClient } from '@tanstack/react-query'
import { useCommand } from '@/data/requests'
import { Failure } from '@/data/rpc'
import { explain } from '@/data/errors'
import { useT } from '@/i18n'
import { JobPhotos } from '@/jobs/photos'
import { discardMedia, PhotoButton } from '@/media'
import { blocked, chosenPhotos, selectionPlan } from '@/media/photo-decisions'
import { PhotoNotice, useRetryTime } from '@/media/photo-notice'
import { usePhotoCheck } from '@/media/use-photo-check'
import { Button, LinkButton, Notice, Row, T } from '@/ui/controls'
import { ImageIcon, PlusIcon } from '@/ui/icons'
import { color } from '@/ui/theme'
import { Sheet } from '@/ui/page'
import type { PersonView, WorkProfile } from './models.ts'
import { Group, Section } from './shared.tsx'
import { samePhotos, sameWork } from './worker.ts'

const limit=6

export function WorkGallery({ids=[],active,onEdit,disabled}:{
  ids?:string[];active:boolean;onEdit?:()=>void;disabled?:boolean
}) {
  const t=useT()
  if (!ids.length) return onEdit ? <Group>
    <View testID="work-photos">
      <Row testID="work-photos-edit" icon={ImageIcon} label={t('Moji radovi')}
        detail={t('Dodajte do šest fotografija')} disabled={disabled} onPress={onEdit}
        trailing={<PlusIcon color={color.green} size={22}/>}/>
    </View>
  </Group> : null
  if (!onEdit && !active) return null
  return <Section title={onEdit?t('Moji radovi'):t('Radovi')}>
    <View style={s.gallery} testID={onEdit?'work-photos':'public-work-photos'}>
      <JobPhotos ids={ids}/>
      {onEdit && <>
        {!active && <T tone="detail" muted>{t('Radovi će biti vidljivi kada aktivirate radni profil.')}</T>}
        <Button testID="work-photos-edit" variant="soft" disabled={disabled} onPress={onEdit}
          label={t('Izmenite fotografije')}/>
      </>}
    </View>
  </Section>
}

type EditorProps={
  initial:WorkProfile
  current:WorkProfile|null|undefined
  refreshing:boolean
  refresh:()=>Promise<WorkProfile|undefined>
  onClose:()=>void
}
type Receipt={id:string;version:number;photoIds:string[]}

export function WorkPhotoEditor({initial,current,refreshing,refresh,onClose}:EditorProps) {
  const t=useT()
  const cache=useQueryClient()
  const command=useCommand()
  const [base,setBase]=useState(initial)
  const [ids,select]=useState(initial.photoIds??[])
  const [focus,show]=useState<string>()
  const [picking,pick]=useState(false)
  const [invalid,unverified]=useState(false)
  const [overflow,over]=useState(false)
  const previous=base.photoIds??[]
  const added=ids.filter(id=>!previous.includes(id))
  const checks=usePhotoCheck(added,undefined,false)
  const plan=selectionPlan(added,checks.known,Date.now())
  const delay=useRetryTime(plan.retryAt)
  const denied=added.find(id=>blocked(checks.known[id]?.result))
  const ready=chosenPhotos(added,added,checks.known).length===added.length
  const busy=picking || checks.busy || command.pending
  const changed=!samePhotos(ids,previous)
  const conflict=!sameWork(current,base) || invalid || command.error instanceof Failure && command.error.code==='STALE'
  const uncertain=command.error instanceof Failure && command.error.uncertain
  const submitting=useRef(false)
  const disposable=useRef(new Set<string>())
  // Only fresh uploads that have never been submitted can be discarded here.
  // A missing receipt leaves ownership with the server until reconciliation.
  const release=(id:string)=>{
    if (disposable.current.delete(id)) void discardMedia(id).catch(()=>{})
  }
  useEffect(()=>()=>{
    for (const id of disposable.current) release(id)
  },[])

  function choose(next:string[],selected?:string) {
    command.clear()
    checks.reset()
    over(false)
    select(next)
    show(selected)
  }
  function append(batch:string[]) {
    const fresh=[...new Set(batch)].filter(id=>id && !ids.includes(id) && !previous.includes(id))
    for (const id of fresh) disposable.current.add(id)
    if (!fresh.length || ids.length+fresh.length>limit || submitting.current) {
      fresh.forEach(release)
      return
    }
    choose([...ids,...fresh],fresh[0])
  }
  function remove(id:string,index:number) {
    if (busy || submitting.current || uncertain || ids[index]!==id) return
    release(id)
    const next=ids.filter(item=>item!==id)
    choose(next,next[index]??next.at(-1))
  }
  function confirmed(photoIds:string[]) {
    const profile=['work.profile',{}]
    const person=['work.person',{userId:base.userId}]
    // An older read, including a hidden public preview, must not put a
    // removed photo back after this write or an acknowledged retry.
    void cache.cancelQueries({queryKey:profile})
    void cache.cancelQueries({queryKey:person})
    cache.setQueryData<WorkProfile|null>(profile,latest=>
      latest && sameWork(latest,base)?{...latest,photoIds}:latest)
    cache.setQueryData<PersonView>(person,latest=>{
      if (latest?.person.id!==base.userId || !latest.work?.active || !base.active) return latest
      const visible=latest.work.photoIds??[]
      // A public preview can be a subset. Keep unrelated photos, and never reintroduce a hidden one.
      const next=samePhotos(visible,previous) ? photoIds :
        visible.filter(id=>!previous.includes(id) || photoIds.includes(id))
      return samePhotos(visible,next) ? latest : {...latest,work:{...latest.work,photoIds:next}}
    })
    void cache.invalidateQueries({queryKey:profile})
    void cache.invalidateQueries({queryKey:person})
    onClose()
  }
  async function reload() {
    const latest=await refresh()
    if (!latest || latest.userId!==base.userId) return
    const saved=latest.photoIds??[]
    for (const id of saved) disposable.current.delete(id)
    if (samePhotos(saved,ids)) return confirmed(saved)
    // Retain newly picked files across a concurrent change. Never silently
    // drop another device's images to make room or reapply an old deletion.
    const next=samePhotos(saved,previous)?ids:[...new Set([...saved,...added])]
    if (next.length>limit) {
      command.clear()
      unverified(true)
      over(true)
      return
    }
    setBase(latest)
    unverified(false)
    choose(next,added[0])
  }
  async function save() {
    if (submitting.current || busy || refreshing || conflict || !ready || !changed || ids.length>limit) return
    submitting.current=true
    for (const id of added) disposable.current.delete(id)
    try {
      const result=await command.run<Receipt>('work.photos',{
        version:base.version,previousIds:previous,mediaIds:ids,confirm:true,
      })
      if (!result) return
      if (result.id!==base.userId || result.version!==base.version || !Array.isArray(result.photoIds) ||
          !samePhotos(result.photoIds,ids)) { unverified(true);return }
      confirmed(result.photoIds)
    } finally { submitting.current=false }
  }
  // Re-select the adjacent or rejected photo even if it was also the
  // initial one before the user swiped to another photo.
  const viewerKey=ids.length+'/'+(denied?'denied/'+denied:focus??'')
  const close=()=>{ if (!busy && !submitting.current) onClose() }
  return <Sheet visible title={t('Moji radovi')} onClose={close} testID="work-photos-editor">
    <T muted tone="detail">{base.active?t('Radovi su javni samo dok je radni profil aktivan.'):
      t('Radovi će biti vidljivi kada aktivirate radni profil.')}</T>
    {!!ids.length && <JobPhotos key={viewerKey} ids={ids} initialId={denied??focus} caption={(id,index)=>
      <View style={s.caption}>
        <T muted tone="detail">{t('Fotografija {n}',{n:index+1})} / {ids.length}</T>
        <LinkButton danger disabled={busy || uncertain} label={t('Uklonite fotografiju')}
          testID="work-photo-remove" style={s.remove} onPress={()=>remove(id,index)}/>
      </View>}/>}
    {!ids.length && <T>{changed?t('Sačuvaćete profil bez fotografija radova.'):
      t('Pokažite svoj rad na najviše šest fotografija.')}</T>}
    {!!denied && <View style={s.reason}>
      <T tone="action">{t('Fotografija {n}',{n:ids.indexOf(denied)+1})}</T>
      <PhotoNotice value={checks.known[denied]}/>
    </View>}
    {ids.length<limit && !uncertain && !conflict && <PhotoButton kind="TASK_PHOTO" limit={limit-ids.length}
      disabled={busy} label={t('Izaberite fotografije')} onBusyChange={pick} onReady={append}/>}
    {checks.failure && <Notice kind="warning" text={t('Provera fotografije nije završena. Pokušajte ponovo.')}/>}
    <Notice text={overflow?t('Nema mesta za sve fotografije. Uklonite neku od novih i ponovo učitajte profil.'):
      conflict?t('Podaci su se promenili. Osvežite prikaz pre potvrde.'):explain(t,command.error)}/>
    {conflict || uncertain ? <Button testID="work-photos-refresh" label={t('Učitajte sačuvane podatke')}
      onPress={reload} loading={refreshing} disabled={busy}/> : null}
    {!conflict && !denied && changed && (ready ?
      <Button testID="work-photos-save" onPress={save} loading={command.pending} disabled={busy || refreshing}
        label={uncertain?t('Ponovite isti zahtev'):base.active && ids.length?t('Objavite radove'):t('Sačuvajte izmene')}/>
      : plan.status.length ? <Button testID="work-photos-status" label={t('Proverite ishod')} loading={checks.busy}
        disabled={busy} onPress={()=>void checks.check(plan.status,false)}/>
      : plan.review.length ? <>
        <T tone="detail">{t('Google Gemini proverava da li su nove fotografije prikladne za javni profil.')}</T>
        <Button testID="work-photos-check" label={t('Dozvoljavam proveru')} loading={checks.busy}
          disabled={busy} onPress={()=>void checks.check(plan.review,true)}/>
      </> : delay>0 && <T muted tone="detail">{t('Pokušajte ponovo za {n} s.',{n:delay})}</T>)}
    <LinkButton label={t('Odustanite od izmene')} testID="work-photos-cancel" onPress={close} disabled={busy}/>
  </Sheet>
}

const s=StyleSheet.create({
  gallery:{gap:12,paddingVertical:12},
  caption:{flexDirection:'row',alignItems:'center',justifyContent:'space-between',gap:6,flexWrap:'wrap'},
  remove:{maxWidth:'100%'},
  reason:{gap:4},
})
