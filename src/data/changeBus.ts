/**
 * One signal of change for the whole app (owner, 17.12.2026): a screen shows what it already read and reads again only when
 * something it shows has changed, at once and while it is on screen, instead of reading everything on every visit.
 *
 * Two sources mark parts of the app as changed:
 * - a server event for this account (the per-account realtime hint names its type: a new application, a message, a task for me…);
 * - the person's own successful command (publish, apply, choose, cancel…): everything is marked, so no screen shows the state
 *   from before the person's own action.
 * Each part has a version; a reader remembers the versions it read at and reads again when one moved.
 */
export type ChangeArea = 'tasks' | 'applications' | 'agreements' | 'messages' | 'forMe' | 'profile' | 'map';
export const ALL_CHANGE_AREAS: readonly ChangeArea[] = ['tasks', 'applications', 'agreements', 'messages', 'forMe', 'profile', 'map'];

/** Which parts an event concerns. An event the app does not know marks everything (safe: one extra read). */
const AREAS_BY_EVENT: Readonly<Record<string, readonly ChangeArea[]>> = {
  OPPORTUNITY_AVAILABLE: ['forMe', 'map'],
  RESPONSE_RECEIVED: ['tasks'],
  RESPONSE_VIEWED: ['applications'],
  RESPONSE_SELECTED: ['applications', 'agreements', 'messages', 'tasks'],
  MESSAGE_RECEIVED: ['messages', 'agreements', 'applications', 'tasks'],
  AGREEMENT_CANCELLED: ['agreements', 'tasks', 'applications', 'messages', 'map', 'forMe'],
  COMPLETION_REQUIRED: ['agreements'],
  EXECUTION_STATE_CHANGED: ['agreements', 'tasks'],
  REVIEW_RECEIVED: ['profile', 'agreements'],
};

const versions = new Map<ChangeArea, number>(ALL_CHANGE_AREAS.map(area => [area, 0]));
const listeners = new Set<(areas: readonly ChangeArea[]) => void>();

export function changeAreasOf(eventType: string | null | undefined): readonly ChangeArea[] {
  return (eventType && AREAS_BY_EVENT[eventType]) || ALL_CHANGE_AREAS;
}

export function markChanged(areas: readonly ChangeArea[] = ALL_CHANGE_AREAS): void {
  if (!areas.length) return;
  for (const area of areas) versions.set(area, (versions.get(area) ?? 0) + 1);
  for (const listener of [...listeners]) { try { listener(areas); } catch { /* One reader cannot stop another. */ } }
}

/** A stamp of the given parts: equal stamps mean nothing in them changed between two moments. */
export function changeStamp(areas: readonly ChangeArea[]): string {
  return areas.map(area => versions.get(area) ?? 0).join('.');
}

export function onChange(areas: readonly ChangeArea[], listener: () => void): () => void {
  const wrapped = (changed: readonly ChangeArea[]) => { if (changed.some(area => areas.includes(area))) listener(); };
  listeners.add(wrapped);
  return () => { listeners.delete(wrapped); };
}

/** Reads have these prefixes; any other RPC is a command whose success may change what screens show. */
const READ_PREFIXES = ['rpc_list_', 'rpc_get_', 'rpc_read_', 'rpc_home_', 'rpc_discovery', 'rpc_resolve_activity', 'rpc_count_',
  'rpc_my_', 'rpc_public_', 'rpc_search_', 'rpc_check_', 'rpc_preview_', 'rpc_closure_api_guard', 'rpc_support_capabilities'];
export function isCommandRpc(name: string): boolean {
  return !READ_PREFIXES.some(prefix => name.startsWith(prefix));
}
