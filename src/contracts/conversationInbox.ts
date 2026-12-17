export const CONVERSATION_INBOX_PAGE_SIZE = 30;
/** Existing rpc_list_my_conversations_v1 admission; no larger server window is assumed. */
export const CONVERSATION_INBOX_MAX_READ_SIZE = 50;
/** One admitted conversation, never a notification event or a grouping by person. */
/** APPLICATION (owner, 17.12.2026): a conversation before a Dogovor; `id` and `routeAgreementId` are the application. */
export type ConversationInboxKind = 'AGREEMENT' | 'GROUP' | 'APPLICATION';
export type ConversationInboxCursor = Readonly<{
  snapshotAt: string;
  lastAt: string;
  kind: ConversationInboxKind;
  id: string;
}>;
export type ConversationInboxItem = Readonly<{
  kind: ConversationInboxKind;
  id: string;
  routeAgreementId: string;
  task: Readonly<{ id: string; title: string }>;
  counterpart: Readonly<{ profileId: string; displayName: string }> | null;
  lastMessage: Readonly<{
    id: string;
    createdAt: string;
    mine: boolean;
    kind: 'TEXT' | 'PHOTO' | 'VOICE';
    preview: string | null;
  }>;
  /** Unknown is null. Private conversations have no authoritative unread counter. */
  unreadMessageCount: number | null;
  /** Private Agreement lifecycle; group membership has no equivalent single-Agreement status. */
  closed: boolean | null;
}>;
export type ConversationInboxPage = Readonly<{
  schema: 'MY_CONVERSATIONS_PAGE_V1';
  accountId: string;
  authoritative: true;
  asOf: string;
  snapshotAt: string;
  items: readonly ConversationInboxItem[];
  nextCursor: ConversationInboxCursor | null;
}>;
