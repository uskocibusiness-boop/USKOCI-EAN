import type { InboxItem, InboxPage, InboxPort, InboxRole, InboxTarget } from '../contracts/inbox';

export type InboxState = {
  page: InboxPage | null;
  loading: boolean;
  paging: boolean;
  acting: string | null;
  error: 'load' | 'page' | 'action' | null;
  unavailable: boolean;
};

// Request ownership lives outside rendering. A blurred screen, replaced role or
// signed-out account cannot publish an old response or navigate the new session.
export function createInboxModel(port: InboxPort, role: InboxRole | null, isCurrent: () => boolean,
  resolveMessage?: (eventId: string, signal: AbortSignal) => Promise<InboxTarget>,
  resolveApplication?: (eventId: string, needId: string, signal: AbortSignal) => Promise<InboxTarget>) {
  let state: InboxState = {page:null,loading:false,paging:false,acting:null,error:null,unavailable:false};
  let active = false;
  let epoch = 0;
  let messageRead: AbortController | null = null;
  let pendingArrival = false;
  let arrivalRead: number | null = null;
  const listeners = new Set<() => void>();
  const valid = (token: number) => active && token === epoch && isCurrent();
  function set(patch: Partial<InboxState>) {
    state = {...state,...patch};
    listeners.forEach(fn => fn());
  }
  function confirmedRead(id: string, readAt: string): InboxPage | null {
    const previous = state.page;
    if (!previous) return null;
    const wasUnread = previous.items.some(row => row.id === id && row.readAt === null);
    return {...previous,items:previous.items.map(row => row.id === id ? {...row,readAt} : row),
      unreadCount:Math.max(0,previous.unreadCount-(wasUnread ? 1 : 0))};
  }
  function drainArrival() {
    if (!pendingArrival || !active || !isCurrent() || state.acting || state.loading || state.paging || arrivalRead !== null) return;
    pendingArrival = false;
    void arrived();
  }
  function beginAction() {
    // The command invalidates a head read that started before its receipt.
    // Keep that hint queued, and keep its single-flight slot until it settles.
    if (arrivalRead !== null) pendingArrival = true;
    return ++epoch;
  }
  async function refresh() {
    if (!active || !isCurrent() || state.acting) return;
    const token = ++epoch;
    arrivalRead = null;
    set({loading:true,paging:false,error:null,unavailable:false});
    try {
      const page = await port.list(role);
      if (valid(token)) set({page,loading:false});
    } catch {
      if (valid(token)) set({loading:false,error:'load'});
    } finally { drainArrival(); }
  }
  /**
   * WI-39: something new arrived (a server hint, never content). The first page is read again quietly: no spinner, no
   * error over what is shown, and older pages the person already loaded stay below the fresh head. A hint during an
   * action, opening read or older-page read queues one fresh head read after that operation settles.
   */
  async function arrived() {
    if (!active || !isCurrent()) return;
    if (state.acting || state.loading || state.paging || arrivalRead !== null) { pendingArrival = true; return; }
    if (!state.page) return refresh();
    const token = ++epoch;
    arrivalRead = token;
    try {
      const head = await port.list(role);
      if (!valid(token) || state.acting || !state.page) return;
      if (state.paging) { pendingArrival = true; return; }
      const previous = state.page, last = head.items.at(-1);
      const ids = new Set(head.items.map(item => item.id));
      const older = (item: InboxItem) => !!last && (Date.parse(item.occurredAt) < Date.parse(last.occurredAt)
        || (item.occurredAt === last.occurredAt && item.id < last.id));
      const tail = head.hasMore ? previous.items.filter(item => !ids.has(item.id) && older(item)) : [];
      set({page: tail.length ? {...head, items: [...head.items, ...tail], hasMore: previous.hasMore} : head,
        error: state.error === 'action' ? 'action' : null});
    } catch { /* The list on screen stays; the next focus, pull or hint reads again. */ }
    finally {
      if (arrivalRead === token) {
        arrivalRead = null;
        drainArrival();
      }
    }
  }
  async function more() {
    if (!active || !isCurrent() || state.loading || state.paging || state.acting || !state.page?.hasMore) return;
    const token = epoch;
    const last = state.page.items.at(-1)!;
    set({paging:true,error:null});
    try {
      const next = await port.list(role,{at:last.occurredAt,id:last.id});
      if (!valid(token)) return;
      const ids = new Set(state.page!.items.map(item => item.id));
      set({paging:false,page:{...next,items:[...state.page!.items,...next.items.filter(item=>!ids.has(item.id))]}});
    } catch {
      if (valid(token)) set({paging:false,error:'page'});
    } finally { drainArrival(); }
  }
  async function open(item: InboxItem): Promise<InboxTarget | null> {
    if (!active || !isCurrent() || state.acting || state.loading || state.paging) return null;
    // A memoised row can outlive its account/filter/page. Only an event still in this
    // read may start an acknowledgement; the server remains the destination authority.
    if (!state.page?.items.some(row => row.id === item.id && row.eventType === item.eventType
      && row.role === item.role && row.occurredAt === item.occurredAt)) return null;
    const token = beginAction();
    set({acting:item.id,error:null,unavailable:false});
    const controller = item.eventType === 'MESSAGE_RECEIVED' || item.eventType === 'RESPONSE_RECEIVED' || item.eventType === 'RESPONSE_UPDATED'
      ? new AbortController() : null;
    if (controller) messageRead = controller;
    try {
      // Opening a message notification is only an attempt to reach its conversation.
      // The shown thread owns its read acknowledgement; a failed/unavailable landing
      // must not settle unseen content. Explicit read-all remains a separate intent.
      if (item.eventType !== 'MESSAGE_RECEIVED') {
        const readAt = await port.read(item.id);
        if (!valid(token)) return null;
        const page = confirmedRead(item.id,readAt);
        if (page) set({page});
      }
      // P4 resolves this recipient's event to its canonical message. Never downgrade a
      // failed/absent resolver to the legacy Agreement-only target or a newest-row guess.
      if (item.eventType === 'MESSAGE_RECEIVED' && !resolveMessage) throw new Error('INBOX_MESSAGE_TARGET_UNCONFIRMED');
      let target = item.eventType === 'MESSAGE_RECEIVED' ? await resolveMessage!(item.id, controller!.signal) : await port.resolve(item.id);
      if (!valid(token)) return null;
      if (item.eventType === 'MESSAGE_RECEIVED' && target.kind !== 'UNAVAILABLE' && ((target.kind !== 'AGREEMENT_MESSAGE' && target.kind !== 'GROUP_MESSAGE' && target.kind !== 'APPLICATION_MESSAGE')
        || target.eventId.toLowerCase() !== item.id.toLowerCase() || target.role !== item.role)) {
        throw new Error('INBOX_MESSAGE_TARGET_INVALID');
      }
      if (controller && resolveApplication && item.role === 'REQUESTER' && target.kind === 'CANDIDATES' && target.role === 'REQUESTER') {
        const needId = target.id;
        target = await resolveApplication(item.id, needId, controller.signal);
        if (!valid(token)) return null;
        if (!(target.kind === 'CANDIDATES' && target.id === needId && target.role === 'REQUESTER')
          && !(target.kind === 'CANDIDATE' && target.id === needId && target.role === 'REQUESTER'))
          throw new Error('INBOX_APPLICATION_TARGET_INVALID');
      }
      set({acting:null,unavailable:target.kind==='UNAVAILABLE'});
      return target;
    } catch {
      if (valid(token)) set({acting:null,error:'action'});
      return null;
    } finally {
      controller?.abort();
      if (messageRead === controller) messageRead = null;
      drainArrival();
    }
  }
  async function markRead(item: InboxItem): Promise<boolean> {
    if (!active || !isCurrent() || state.acting || state.loading || state.paging || item.readAt) return false;
    if (!state.page?.items.some(row => row.id === item.id && row.eventType === item.eventType
      && row.role === item.role && row.occurredAt === item.occurredAt && row.readAt === null)) return false;
    const token = beginAction();
    set({acting:item.id,error:null,unavailable:false});
    try {
      const readAt = await port.read(item.id);
      if (!valid(token)) return false;
      const page = confirmedRead(item.id,readAt);
      if (!page) { set({acting:null}); return false; }
      set({acting:null,page});
      return true;
    } catch {
      if (valid(token)) set({acting:null,error:'action'});
      return false;
    } finally { drainArrival(); }
  }
  async function readAll() {
    if (!active || !isCurrent() || state.acting || state.loading || state.paging || !state.page) return;
    const token = beginAction();
    const through = state.page.asOf;
    set({acting:'all',error:null,unavailable:false});
    try {
      await port.readAll(through,role);
      if (!valid(token)) return;
      set({acting:null});
      // This read starts after any hint held during read-all. Hints arriving
      // while it runs will queue a new head read in refresh's finally block.
      pendingArrival = false;
      await refresh(); // Server owns timestamps/count, including new arrivals.
    } catch {
      if (valid(token)) set({acting:null,error:'action'});
    } finally { drainArrival(); }
  }
  return {
    canNavigate: () => active && isCurrent(),
    snapshot: () => state,
    subscribe(fn: () => void) { listeners.add(fn); return () => { listeners.delete(fn); }; },
    start() { if (active) return; active=true; set({acting:null}); void refresh(); },
    stop() { active=false; pendingArrival=false; arrivalRead=null; epoch++; messageRead?.abort(); messageRead=null; set({page:null,loading:false,paging:false,acting:null,error:null,unavailable:false}); },
    refresh,arrived,more,open,markRead,readAll,
  };
}
