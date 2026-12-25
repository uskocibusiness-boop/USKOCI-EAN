import type { DateSpan } from '../discovery/dates.ts'
import type { Agreement } from './models.ts'

// byTask returns an owner summary after applying the filters and before
// pagination. The worker and task-specific rows retain their own contract.
export type TaskAgreements = Pick<Agreement,'id'|'taskId'|'task'|'updatedAt'> & {
  owner:true
  ownerSummary:{
    count:number
    covers:number
    people:{initial:string|null; avatarId:string|null}[]
    problem:boolean
    waiting:boolean
    actionUntil:string|null
    reviewUntil:string|null
    matchedDates?:DateSpan
  }
}

export type AgreementListItem = Agreement | TaskAgreements

type AgreementGroup = { id: string; items: readonly Agreement[] }

// Separate pages can carry different versions of the same job. Compare the
// bounded job projection by value, including ordered stops, independently of JSON key order.
function sameTask(a: unknown, b: unknown): boolean {
  if (a === b) return true
  if (!a || !b || typeof a !== 'object' || typeof b !== 'object' || Array.isArray(a) !== Array.isArray(b)) return false
  const keys = Object.keys(a)
  return keys.length === Object.keys(b).length && keys.every(key =>
    Object.prototype.hasOwnProperty.call(b,key) && sameTask(Reflect.get(a,key),Reflect.get(b,key)))
}

function eligible(g: Agreement): g is Agreement & { person: NonNullable<Agreement['person']> } {
  const job = g.task
  return g.owner === true && g.state === 'ACTIVE' && g.restricted === false &&
    g.problemAt == null && g.submittedAt == null && g.dueAt == null && g.doneAt == null &&
    g.cancelUntil == null && g.cancelByMe == null && !g.cancellation &&
    !g.autoDone && !g.mayReview && !g.reviewed && g.reviewUntil == null &&
    !!g.id && !!g.applicationId && !!g.taskId && g.taskId === job?.id && job.mine === true &&
    !job.restricted && !!job.owner?.id && !!g.person?.id && !!g.person.name?.trim() &&
    job.owner.id !== g.person.id && job.people > 1 && job.free >= 0 && Number.isInteger(g.covers) && g.covers > 0 &&
    g.currency === job.currency && g.basis === (job.basis === 'HOURLY' ? 'HOURLY' : 'TOTAL')
}

// Called on the already filtered, deduplicated pages of the main list.
// Keep each agreement intact for its own price, covered places, detail and private thread.
export function groupAgreements(items: readonly Agreement[], taskId?: string): AgreementGroup[] {
  const rows: AgreementGroup[] = []
  let start = 0
  while (start < items.length) {
    const first = items[start]
    let end = start + 1
    if (taskId === undefined && items[end]?.taskId === first.taskId && eligible(first)) {
      const people = new Set([first.person.id])
      const threads = new Set([first.applicationId])
      const ids = new Set([first.id])
      let places = first.covers
      const occupied = first.task.people - first.task.free
      while (end < items.length) {
        const next = items[end]
        if (next.taskId !== first.taskId || !eligible(next) || !sameTask(first.task,next.task) ||
            people.has(next.person.id) || threads.has(next.applicationId) || ids.has(next.id) ||
            places + next.covers > occupied) break
        people.add(next.person.id)
        threads.add(next.applicationId)
        ids.add(next.id)
        places += next.covers
        end++
      }
    }
    // One task can reappear later. Appending a page must not change this key.
    rows.push({ id: first.id, items: items.slice(start,end) })
    start = end
  }
  return rows
}

export type GroupPosition = 'first' | 'middle' | 'last'

// A server that predates byTask still sends individual agreements. Keep its
// original rows and actions rather than inferring totals from a partial page.
export function agreementRows(items: readonly AgreementListItem[], taskId?: string):
  {item:AgreementListItem; part?:GroupPosition}[] {
  if (!items.every((item):item is Agreement => !('ownerSummary' in item))) {
    return items.map(item=>({item}))
  }
  return groupAgreements(items,taskId).flatMap(group=>group.items.map((item,i,all)=>{
    const part: GroupPosition | undefined = all.length===1 ? undefined :
      i===0 ? 'first' : i===all.length-1 ? 'last' : 'middle'
    return {item,part}
  }))
}
