import { useEffect, useRef, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { useQueryClient } from '@tanstack/react-query'
import { useCommand } from '@/data/requests'
import { Failure } from '@/data/rpc'
import { explain } from '@/data/errors'
import { useT } from '@/i18n'
import { JobPhotos } from '@/jobs/photos'
import { discardMedia, MediaPhoto, PhotoButton } from '@/media'
import { blocked, chosenPhotos, selectionPlan } from '@/media/photo-decisions'
import { PhotoNotice, useRetryTime } from '@/media/photo-notice'
import { usePhotoCheck } from '@/media/use-photo-check'
import { Button, IconButton, Notice, T, Touch } from '@/ui/controls'
import { PencilSimpleIcon, TrashSimpleIcon } from '@/ui/icons'
import { color } from '@/ui/theme'
import { Sheet } from '@/ui/page'
import type { PersonView, WorkProfile } from './models.ts'
import { samePhotos, sameWork } from './worker.ts'

const limit=6

type TilesProps={
  ids:string[]
  add?:(size:number)=>React.ReactNode
  remove?:(id:string,index:number)=>void
  disabled?:boolean
  denied?:string
}

// Keep a full tap target below the remove button, even on a narrow sheet.
function WorkTiles({ids,add,remove,disabled,denied}:TilesProps) {
  const t=useT()
  const [width,measure]=useState(0)
  const columns=Math.max(1,Math.min(3,Math.floor((width+8)/104)))
  const size=Math.floor((width+8)/columns)-8
  const trash=(id:string,i:number,full=false)=><Touch
    testID={full?'work-photo-remove-full':'work-photo-remove-'+i} disabled={disabled}
    accessibilityLabel={t('Uklonite fotografiju')+', '+t('Fotografija {n}',{n:i+1})}
    onPress={()=>remove?.(id,i)} style={[s.trash,!full && s.corner]}>
    <View style={s.disc}><TrashSimpleIcon color={color.destructive} size={20}/></View>
  </Touch>
  return <View onLayout={e=>measure(e.nativeEvent.layout.width)} testID="work-tiles">
    <JobPhotos ids={ids} action={remove?(id,i)=>trash(id,i,true):undefined}
      tiles={open=>size>0 && <View style={s.tiles}>
        {ids.map((id,i)=>{
          const label=t('Fotografija {n}',{n:i+1})
          return <View key={id} style={s.tile}>
            <Touch accessibilityLabel={label} accessibilityHint={t('Uvećajte fotografiju')}
              testID={'work-photo-'+i} onPress={()=>open(id)}>
              <MediaPhoto mediaId={id} label={label} style={{width:size,height:size,borderRadius:16}}/>
            </Touch>
            {id===denied && <View pointerEvents="none" style={s.denied} testID={'work-photo-denied-'+i}/>}
            {remove && trash(id,i)}
          </View>
        })}
        {add?.(size)}
      </View>}/>
  </View>
}

export function WorkGallery({ids=[],active,onEdit,disabled,onPicking}:{
  ids?:string[];active:boolean;onEdit?:(chosen?:string[])=>void;disabled?:boolean;onPicking?:(busy:boolean)=>void
}) {
  const t=useT()
  const [error,report]=useState<string>()
  if (!onEdit && (!active || !ids.length)) return null
  return <View style={s.gallery} testID={onEdit?'work-photos':'public-work-photos'}>
    <View style={s.heading}>
      <T tone="card" style={s.title} accessibilityRole="header">{onEdit?t('Moji radovi'):t('Radovi')}</T>
      {onEdit && (ids.length ?
        <IconButton testID="work-photos-edit" plain icon={PencilSimpleIcon} ink={color.green}
          label={t('Izmenite fotografije')} disabled={disabled} onPress={()=>onEdit()}/> :
        <PhotoButton testID="work-photos-edit" kind="TASK_PHOTO" limit={limit} plus
          label={t('Izaberite fotografije')} disabled={disabled} onPhotoError={report}
          onBusyChange={onPicking} onReady={(chosen:string[])=>onEdit(chosen)}/>)}
    </View>
    {onEdit && !ids.length && !!error && <Notice text={error}/>}
    {ids.length ? <WorkTiles ids={ids}/> : <T muted tone="detail">{t('Dodajte do šest fotografija')}</T>}
    {!active && !!ids.length && <T tone="detail" muted>{t('Radovi će biti vidljivi kada aktivirate radni profil.')}</T>}
  </View>
}

type EditorProps={
  initial:WorkProfile
  chosen?:string[]
  current:WorkProfile|null|undefined
  refreshing:boolean
  refresh:()=>Promise<WorkProfile|undefined>
  onClose:()=>void
}
type Receipt={id:string;version:number;photoIds:string[]}

export function WorkPhotoEditor({initial,chosen,current,refreshing,refresh,onClose}:EditorProps) {
  const t=useT()
  const cache=useQueryClient()
  const command=useCommand()
  const [base,setBase]=useState(initial)
  // The first picker opens from an empty profile. Keep new uploads separate
  // from the server snapshot so they still require review and explicit publication.
  const [ids,select]=useState(()=>chosen ?? initial.photoIds ?? [])
  const [pickError,report]=useState<string>()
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
  const disposable=useRef(new Set(chosen))
  // Only fresh uploads that have never been submitted can be discarded here.
  // A missing receipt leaves ownership with the server until reconciliation.
  const release=(id:string)=>{
    if (disposable.current.delete(id)) void discardMedia(id).catch(()=>{})
  }
  useEffect(()=>()=>{
    for (const id of disposable.current) release(id)
  },[])

  function choose(next:string[]) {
    command.clear()
    checks.reset()
    over(false)
    select(next)
    report(undefined)
  }
  function append(batch:string[]) {
    const fresh=[...new Set(batch)].filter(id=>id && !ids.includes(id) && !previous.includes(id))
    for (const id of fresh) disposable.current.add(id)
    if (!fresh.length || ids.length+fresh.length>limit || submitting.current) {
      fresh.forEach(release)
      return
    }
    choose([...ids,...fresh])
  }
  function remove(id:string,index:number) {
    if (busy || submitting.current || uncertain || ids[index]!==id) return
    release(id)
    choose(ids.filter(item=>item!==id))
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
    choose(next)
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
  const close=()=>{ if (!busy && !submitting.current) onClose() }
  const canAdd=ids.length<limit && !uncertain && !conflict
  return <Sheet visible title={t('Moji radovi')} onClose={close} testID="work-photos-editor">
    {!base.active && <T muted tone="detail">{t('Radovi će biti vidljivi kada aktivirate radni profil.')}</T>}
    <WorkTiles ids={ids} remove={remove} disabled={busy || uncertain} denied={denied}
      add={canAdd?size=><PhotoButton kind="TASK_PHOTO" tile={size} limit={limit-ids.length} disabled={busy}
        label={t('Izaberite fotografije')} onPhotoError={report} onBusyChange={pick} onReady={append}/>:undefined}/>
    {!ids.length && <T tone="detail" muted>{changed?t('Sačuvaćete profil bez fotografija radova.'):
      t('Pokažite svoj rad na najviše šest fotografija.')}</T>}
    {!!denied && <View style={s.reason}>
      <T tone="action">{t('Fotografija {n}',{n:ids.indexOf(denied)+1})}</T>
      <PhotoNotice value={checks.known[denied]}/>
    </View>}
    <Notice text={pickError}/>
    {checks.failure && <Notice kind="warning" text={t('Provera fotografije nije završena. Pokušajte ponovo.')}/>}
    <Notice text={overflow?t('Nema mesta za sve fotografije. Uklonite neku od novih i ponovo učitajte profil.'):
      conflict?t('Podaci su se promenili. Osvežite prikaz pre potvrde.'):explain(t,command.error)}/>
    {conflict || uncertain ? <Button testID="work-photos-refresh" label={t('Učitajte sačuvane podatke')}
      onPress={reload} loading={refreshing} disabled={busy}/> : null}
    {!conflict && !denied && changed && (ready ?
      <Button testID="work-photos-save" onPress={save} loading={command.pending} disabled={busy || refreshing}
        label={uncertain?t('Ponovite isti zahtev'):base.active && added.length?t('Objavite radove'):t('Sačuvajte izmene')}/>
      : plan.status.length ? <Button testID="work-photos-status" label={t('Proverite ishod')} loading={checks.busy}
        disabled={busy} onPress={()=>void checks.check(plan.status,false)}/>
      : plan.review.length ? <>
        <T tone="detail" muted>{t('Google Gemini proverava nove fotografije pre javne objave.')}</T>
        <Button testID="work-photos-check" label={t('Dozvoljavam proveru')} loading={checks.busy}
          disabled={busy} onPress={()=>void checks.check(plan.review,true)}/>
      </> : delay>0 && <T muted tone="detail">{t('Pokušajte ponovo za {n} s.',{n:delay})}</T>)}
  </Sheet>
}

const s=StyleSheet.create({
  gallery:{gap:8},
  heading:{flexDirection:'row',alignItems:'center',justifyContent:'space-between',gap:10},
  title:{flexShrink:1},
  tiles:{flexDirection:'row',flexWrap:'wrap',gap:8},
  tile:{borderRadius:16,backgroundColor:color.wash},
  trash:{width:48,height:48,alignItems:'center',justifyContent:'center'},
  corner:{position:'absolute',top:0,right:0},
  disc:{width:33,height:33,borderRadius:17,alignItems:'center',justifyContent:'center',backgroundColor:color.paper,
    boxShadow:'0px 1px 5px rgba(24,48,30,.14)'},
  denied:{position:'absolute',top:0,bottom:0,left:0,right:0,borderRadius:16,borderWidth:3,borderColor:color.destructive},
  reason:{gap:4},
})
