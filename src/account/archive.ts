export type ExportPage = { rows: { kind: string; data: unknown }[]; next: number | null }
export type ExportFile = {
  write: (bytes: Uint8Array) => Promise<void>
  close: () => void
  remove: () => void
}

export class PartialExport extends Error {}

export type ExportScope = { owner: string; sessionId: string; until: number }

// A local hint can only narrow retries. The RPC remains the authority on
// ownership, the authenticated session and the lifetime of each snapshot.
export function exportScope(session: { user:{id:string}; access_token:string } | null, now=Date.now()): ExportScope | undefined {
  if (!session) return
  try {
    const payload = session.access_token.split('.')[1].replace(/-/g,'+').replace(/_/g,'/')
    const { sub, session_id, exp } = JSON.parse(atob(payload.padEnd(Math.ceil(payload.length/4)*4,'=')))
    if (sub !== session.user.id || typeof session_id !== 'string' ||
        !/^[a-f\d]{8}(?:-[a-f\d]{4}){3}-[a-f\d]{12}$/i.test(session_id) ||
        !Number.isSafeInteger(exp) || exp*1000<=now) return
    return { owner:sub, sessionId:session_id, until:Math.min(exp*1000,now+7*24*3600_000) }
  } catch { return }
}

export function sameExportSession(a:ExportScope, b?:ExportScope) {
  return a.owner===b?.owner && a.sessionId===b.sessionId
}

// An interrupted page can stall after the headers arrive. Stop waiting
// immediately, but never close the file underneath a native write.
function nextPage(read:Promise<ExportPage>, signal:AbortSignal) {
  let stop:()=>void
  const cancelled = new Promise<never>((_,reject)=>{
    stop=()=>reject(new Error('CANCELLED'))
    if (signal.aborted) stop()
    else signal.addEventListener('abort',stop)
  })
  return Promise.race([read,cancelled]).finally(()=>signal.removeEventListener('abort',stop))
}

function validate(page: ExportPage, cursor: number | undefined) {
  if (!page || !Array.isArray(page.rows) || page.rows.some(row =>
    !row || typeof row.kind !== 'string' || !row.kind || row.data === undefined)) {
    throw new Error('INVALID_PAGE')
  }
  if (page.next !== null && (!Number.isSafeInteger(page.next) || page.next <= (cursor ?? 0))) {
    throw new Error('INVALID_CURSOR')
  }
}

// One destination and one page at a time. Do not copy arbitrary response fields
// (such as internal pagination metadata) or cache export pages in the app.
export async function writeExport({
  signal, page, create,
}: {
  signal: AbortSignal
  page: (cursor?: number) => Promise<ExportPage>
  create: () => ExportFile
}) {
  const encoder = new TextEncoder()
  const check = () => { if (signal.aborted) throw new Error('CANCELLED') }
  let file: ExportFile | undefined
  let cursor: number | undefined
  let rows = 0
  try {
    for (;;) {
      check()
      const next = await nextPage(page(cursor), signal)
      check()
      validate(next, cursor)
      const prefix = file ? '' : '{"rows":['
      const items = next.rows.map(({ kind, data }) => JSON.stringify({ kind, data }))
      const content = prefix + (rows && items.length ? ',' : '') + items.join(',') + (next.next === null ? ']}' : '')
      file ??= create()
      if (content) await file.write(encoder.encode(content))
      check()
      rows += items.length
      if (next.next === null) break
      cursor = next.next
    }
    file.close()
    return rows
  } catch (cause) {
    if (file) {
      try { file.close() } catch { /* still try to remove this incomplete export */ }
      try { file.remove() } catch { throw new PartialExport() }
    }
    throw cause
  }
}
