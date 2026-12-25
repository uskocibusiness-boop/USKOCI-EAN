import type { AlertSummary } from '../../supabase/functions/_shared/alert-copy.ts'

export type AlertKind = 'MESSAGE' | 'TASK_MATCH' | 'APPLICATION' | 'OFFER' | 'SELECTION' | 'AGREEMENT' |
  'QUESTION' | 'REVIEW' | 'REMINDER' | 'SUPPORT' | 'ACCOUNT'
export type AlertItem = {
  id: string; kind: AlertKind; createdAt: string; read: boolean
  count: number; unreadCount: number; summary: AlertSummary; otherName?: string
}
export type AlertPage = { items: AlertItem[]; hasMore: boolean; unread: number; through: string | null }
export type AlertCursor = { before?: string; through?: string }
export type Destination = { id: string; kind: AlertKind; data: Record<string,unknown>; visible: boolean; present?: boolean }

export function isUuid(value: unknown): value is string {
  return typeof value === 'string' && /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/.test(value)
}

export function nextAlertPage(page: AlertPage): AlertCursor | undefined {
  const before = page.items.at(-1)?.id
  if (page.hasMore && isUuid(before) && isUuid(page.through)) return { before, through: page.through }
}

// The OS notification is a hint only. Discard supplied URLs, route names,
// account ids and every other field, even when the source appears genuine.
export function hint(data: unknown): string | undefined {
  if (!data || typeof data !== 'object' || Array.isArray(data) || !('eventId' in data) || !Object.hasOwn(data,'eventId')) return
  return isUuid(data.eventId) ? data.eventId : undefined
}

// Only construct routes from the authenticated alerts.open response.
export function routeFor(id: string, target: Destination): string | undefined {
  if (!isUuid(id) || target?.id !== id || !target.data
      || typeof target.data !== 'object' || Array.isArray(target.data)) return
  const { taskId, questionId, applicationId, agreementId, threadId, caseId } = target.data
  switch (target.kind) {
    case 'MESSAGE': return isUuid(threadId) ? '/razgovor/' + threadId : undefined
    case 'TASK_MATCH':
    case 'QUESTION':
      if (!isUuid(taskId)) return
      return '/zadatak/' + taskId + '?tab=overview' +
        (target.kind==='QUESTION' && isUuid(questionId) ? '&questionId='+questionId : '')
    case 'APPLICATION':
    case 'OFFER':
      // The author and the applicant both receive APPLICATION. Only the author
      // has an applications tab, but both can open their one authorized record.
      return isUuid(taskId) && isUuid(applicationId) ? '/prijava/' + applicationId : undefined
    case 'SELECTION':
    case 'AGREEMENT':
    case 'REVIEW': return isUuid(agreementId) ? '/dogovor/' + agreementId + '?tab=overview' : undefined
    case 'REMINDER':
      if (agreementId == null) return '/raspored'
      return isUuid(agreementId) ? '/raspored?agreementId=' + agreementId : undefined
    case 'SUPPORT': return isUuid(caseId) ? '/podrska/' + caseId : undefined
    case 'ACCOUNT': return '/profil'
  }
}
