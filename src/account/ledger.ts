import { instantMillis, isCurrencyCode } from '../region/index.ts'
import { accountId } from './logic.ts'
import type { Earnings } from './models.ts'

export type Cursor = { before: string; beforeId: string }

// Keep the exact server timestamp (including microseconds) and the tie-breaker.
// A rate applies to one person per hour. A fixed share already covers all their places.
export function earningPage(data: Earnings, active: boolean) {
  if (!Array.isArray(data?.totals) || !Array.isArray(data?.items) || data.items.length > 25) return null
  const currencies = new Set<string>()
  let count = 0
  for (const total of data.totals) {
    if (!total || !isCurrencyCode(total.currency) || currencies.has(total.currency) ||
      !Number.isSafeInteger(total.minor) || total.minor < 0 ||
      !Number.isSafeInteger(total.count) || total.count < 0 ||
      !Number.isSafeInteger(total.hourlyCount) || total.hourlyCount < 0 || total.hourlyCount > total.count ||
      (total.count === total.hourlyCount && total.minor !== 0)) return null
    currencies.add(total.currency)
    count += total.count
  }
  if (!Number.isSafeInteger(count) || count < data.items.length) return null
  let next: Cursor | undefined
  const ids = new Set<string>()
  for (const item of data.items) {
    if (!item || !accountId(item.id) || ids.has(item.id) || typeof item.title !== 'string' ||
      !currencies.has(item.currency) || !Number.isSafeInteger(item.amount) || item.amount < 1 ||
      !Number.isInteger(item.covers) || item.covers < 1 || item.covers > 50 ||
      (item.basis !== 'TOTAL' && item.basis !== 'HOURLY') || active !== (item.doneAt === null)) return null
    ids.add(item.id)
    const before = item.doneAt ?? item.createdAt
    try { instantMillis(before) } catch { return null }
    next = { before, beforeId: item.id }
  }
  return {
    totals: data.totals.map(total => ({ ...total, fixedCount: total.count - total.hourlyCount })),
    items: data.items,
    count,
    next: data.items.length === 25 ? next : undefined,
  }
}
