import type { Application } from './models.ts'

export type ApplicantOrder = 'SUBMITTED' | 'PRICE' | 'RATING'

function exactAmount(item: Application) {
  const value = item.selectionAmount ?? (item.minimum === item.amount ? item.amount : null)
  return value != null && Number.isSafeInteger(value) && value > 0 ? value : undefined
}

function comparablePrice(item: Application, first: Application) {
  if (!item.currency || item.currency !== first.currency || item.basis !== first.basis ||
    !Number.isInteger(item.covers) || item.covers < 1 || exactAmount(item) === undefined) return false
  // Hourly prices are per person. A total is for all the seats covered by this application.
  return item.basis === 'HOURLY' || (item.basis === 'TOTAL' && item.covers === first.covers)
}

function rated(item: Application) {
  const person = item.worker
  return person?.rating != null && Number.isFinite(person.rating) && person.rating >= 1 && person.rating <= 5 &&
    Number.isInteger(person.reviews) && person.reviews > 0
}

// Only the task owner's list uses this projection. The cursor and any
// personal outcomes or existing agreements keep using the original rows.
export function orderedApplicants(rows: readonly Application[], complete: boolean, requested: ApplicantOrder) {
  const items = rows.filter(item => !item.blocked && item.state !== 'WITHDRAWN')
  const first = items[0]
  const canCompare = complete && items.length > 1 && items.every(item => item.taskId === first.taskId)
  const price = canCompare && items.every(item => comparablePrice(item, first))
  const rating = canCompare && items.every(rated)
  const order = requested === 'PRICE' && price ? 'PRICE' : requested === 'RATING' && rating ? 'RATING' : 'SUBMITTED'
  // SQL returns applied_at ASC, id ASC. Stable ties preserve its full
  // timestamp precision without re-parsing or reversing individual pages.
  if (order === 'PRICE') items.sort((a,b) => exactAmount(a)! - exactAmount(b)!)
  if (order === 'RATING') items.sort((a,b) => b.worker!.rating! - a.worker!.rating!)
  return { items, order, price, rating } as const
}

// A linked application is a shortcut, never a reason to change the ranking.
export function applicantShortcut(rows: readonly Application[], complete: boolean, id?: string) {
  if (!id) return
  const row = rows.find(item => item.id === id)
  if (row?.blocked || row?.state === 'WITHDRAWN' || (complete && !row)) return
  return row?.agreementId ? '/dogovor/' + row.agreementId : '/prijava/' + id
}
