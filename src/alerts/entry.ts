import { alertCopy } from '../../supabase/functions/_shared/alert-copy.ts'
import { countText } from '../i18n/quantities.ts'
import type { Language } from '../region/index.ts'
import type { AlertItem } from './routes.ts'

// Only alerts.list can return the currently visible counterpart. A review
// identifies the collaboration, not necessarily who wrote the review.
export function inboxCounterpart({ kind,summary,otherName }: AlertItem) {
  if (typeof otherName !== 'string') return
  if (kind === 'APPLICATION') {
    if (!['APPLICATION','DECLINED','WITHDRAWN','TASK_CANCELLED'].includes(summary?.cue ?? '')) return
  } else if (!['MESSAGE','OFFER','SELECTION','AGREEMENT','REVIEW','REMINDER'].includes(kind)) return
  return otherName.trim() || undefined
}

// A group is defined by the server, never by the task name or timestamp.
// A number beside a group is useful only when some, but not all, are new.
export function inboxCopy(item: AlertItem, language: Language) {
  const { kind, count, read, unreadCount } = item
  const summary = kind === 'MESSAGE' || kind === 'SUPPORT' || kind === 'ACCOUNT'
    ? { ...item.summary,cue:kind }
    : item.summary ?? { cue:kind }
  const { headline,detail } = alertCopy(summary,language,'PLACE',true)
  if (kind !== 'MESSAGE' || !Number.isSafeInteger(count) || count <= 0) {
    return { title:headline,detail,partialUnread:0 }
  }
  const partialUnread = !read && unreadCount > 0 && unreadCount < count ? unreadCount : 0
  let title = count === 1 && !read ? headline : countText('message',count,language)
  if (count > 1 && !read && unreadCount === count && (language === 'sr-Latn' || language === 'sr-Cyrl')) {
    const pair = count % 100
    const digit = count % 10
    const form = pair >= 11 && pair <= 14 ? 2 : digit === 1 ? 0 : digit >= 2 && digit <= 4 ? 1 : 2
    const phrases = language === 'sr-Cyrl'
      ? ['нова порука','нове поруке','нових порука']
      : ['nova poruka','nove poruke','novih poruka']
    title = count + ' ' + phrases[form]
  }
  return { title,detail,partialUnread }
}
