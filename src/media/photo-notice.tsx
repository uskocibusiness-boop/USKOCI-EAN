import { useEffect, useState } from 'react'
import { useLocale } from '@/i18n'
import { T } from '@/ui/controls'
import { color } from '@/ui/theme'
import { photoLabels } from '../../supabase/functions/_shared/moderation/photo-labels.ts'
import { blocked, canAttach, type Check } from './photo-decisions.ts'

export function useRetryTime(next: number) {
  const [now,update] = useState(Date.now)
  useEffect(() => {
    if (!next || next <= Date.now()) { update(Date.now());return }
    const timer = setInterval(() => {
      update(Date.now())
      if (next <= Date.now()) clearInterval(timer)
    },1000)
    return () => clearInterval(timer)
  },[next])
  return Math.max(0,Math.ceil((next-now)/1000))
}

export function PhotoNotice({value,brief = false}:{value?:Check;brief?:boolean}) {
  const { language,t } = useLocale()
  const row = value?.result
  if (!row || row.state === 'UNREVIEWED') return null
  if (row.state === 'PENDING') return <T tone="detail" muted accessibilityLiveRegion="polite">{t('Provera fotografije je u toku.')}</T>
  if (!row.reason) return null
  if (canAttach(row) && brief) return null
  // A temporary failure already has a separate countdown or retry action.
  if (row.state === 'RETRY' && row.reason === 'UNCONFIRMED')
    return <T tone="detail" muted accessibilityLiveRegion="polite">{t('Provera fotografije nije uspela.')}</T>
  const { reply } = photoLabels(language,row.reason,null,row.state==='REVIEW')
  return <T tone="detail" accessibilityLiveRegion="polite" ink={canAttach(row)?color.secondary:color.amber}>
    {blocked(row) && !brief ? t('Ova fotografija neće biti objavljena.')+' ' : ''}{reply}
  </T>
}
