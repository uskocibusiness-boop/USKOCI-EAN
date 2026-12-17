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

/**
 * The person's own business commands: their success changes what other screens show. Only these mark the app as changed.
 * Reads, receipts and bookkeeping calls (mark read/displayed/viewed, reveal a contact, open or prepare an AI review, push device
 * registration) are NOT here: a screen that makes one of them while it reads would otherwise mark itself changed and read again,
 * in a loop (phone, 17.12.2026: 120 access reads in 30 seconds on one Dogovor).
 */
const BUSINESS_COMMANDS = new Set([
  'rpc_publish_accepted_ai_task_review', 'rpc_confirm_need_edit_from_review_v2', 'rpc_cancel_need', 'rpc_delete_draft_need',
  'rpc_save_need_draft_from_review', 'rpc_close_remaining_search', 'rpc_reopen_remaining_search', 'rpc_remove_task_photo',
  'rpc_submit_response_with_scope_v2', 'rpc_withdraw_response', 'rpc_decline_response', 'rpc_select_response',
  'rpc_resolve_stale_response_after_need_edit', 'rpc_resolve_stale_response_with_scope_v2',
  'rpc_cancel_agreement', 'rpc_agreement_cancellation_v1', 'rpc_propose_mutual_cancel_v1', 'rpc_respond_mutual_cancel_v1',
  'rpc_withdraw_mutual_cancel_v1', 'rpc_mark_work_done', 'rpc_confirm_completion', 'rpc_report_problem', 'rpc_submit_agreement_review_v2',
  'rpc_send_agreement_message_v2', 'rpc_send_agreement_photo_message_v5', 'rpc_send_agreement_voice_message_v1',
  'rpc_send_application_message_v1', 'rpc_send_group_message_v5', 'rpc_send_group_media_message_v5',
  'rpc_save_worker_ai_review', 'rpc_worker_service_from_application', 'rpc_save_requester_profile',
  'rpc_apply_profile_avatar', 'rpc_clear_profile_avatar', 'rpc_set_account_block', 'rpc_set_my_agreement_period', 'rpc_clear_my_agreement_period',
]);
export function isCommandRpc(name: string): boolean {
  return BUSINESS_COMMANDS.has(name);
}
