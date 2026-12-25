import { useState } from 'react'
import { router } from 'expo-router'
import { explain } from '@/data/errors'
import { useT } from '@/i18n'
import { useAccessState } from '@/support/access'
import { Editor } from '@/support/editor'
import { reportTarget } from '@/support/model'
import { LinkButton, T } from '@/ui/controls'
import type { Person } from './models'
import { PersonDialog } from './person-dialog'
import { useContactChange } from './shared'

// Report and block are independent decisions. A report needs a currently
// visible target. Never copy the post or attempt to recover it after a block.
export function BlockDialog({person,messageId,onClose,onBlocked}:{
  person:Person; messageId?:string; onClose:()=>void; onBlocked:()=>void
}) {
  const t=useT()
  const action=useContactChange()
  const {enabled,focused}=useAccessState()
  const [step,setStep]=useState<'choose'|'report'|'sent'>('choose')
  const target=reportTarget(messageId===undefined?{personId:person.id}:{messageId})
  const block=async()=>{
    if (!action.pending && await action.save('account.block',person.id)) onBlocked()
  }
  if (!focused) return null
  if (step==='report' && target) return <Editor draft={{action:'create',target}} blocked={!enabled}
    onClose={()=>setStep('choose')} onSent={()=>setStep('sent')}/>
  return <PersonDialog person={person} testID="block-dialog" submitID="block-confirm"
    label={t('Blokirajte osobu')} onClose={onClose} onSubmit={block} pending={action.pending}
    error={explain(t,action.error)} destructive>
    <T tone="action">{t('Nećete moći da šaljete jedno drugom privatne poruke ni prijave za zadatke.')}</T>
    {step==='sent' ? <T accessibilityLiveRegion="polite" testID="block-reported">
      {t('Zahtev je poslat podršci. Osoba još nije blokirana.')}
    </T> : <>
      <T>{t('Dok je osoba blokirana, ne možete da prijavite njene poruke ili profil.')}</T>
      {target && <LinkButton label={messageId?t('Prijavite poruku'):t('Prijavite profil ili fotografiju')}
        testID="block-report" disabled={action.pending} onPress={()=>{action.clear();setStep('report')}}/>}
    </>}
    <T>{t('Blokiranje ne prekida postojeći dogovor. Podrška je dostupna i u podešavanjima.')}</T>
    <LinkButton label={t('Pomoć i podrška')} disabled={action.pending} testID="block-support"
      onPress={()=>{onClose();router.push('/podrska')}}/>
  </PersonDialog>
}
