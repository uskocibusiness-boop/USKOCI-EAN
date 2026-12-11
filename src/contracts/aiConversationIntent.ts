/** Advisory result of the existing interview turn. It never grants a write or navigation. */
export const AI_CONVERSATION_INTENT_HEADER = 'x-uskoci-interview-intent';
export const AI_CONVERSATION_INTENT_CAPABILITY = 'v1';
export const AI_CONVERSATION_INTENT_SCHEMA = 'AI_CONVERSATION_INTENT_V1';
export const AI_CONVERSATION_INTENT_KINDS = [
  'NEED_REQUEST', 'NEED_EDIT', 'WORKER_OFFER', 'WORKER_ADD_SERVICE',
  'WORKER_REMOVE_SERVICE', 'WORKER_EDIT_SERVICE', 'WORKER_AREA',
  'CORRECTION', 'CONTINUE', 'QUESTION', 'MIXED', 'UNCLEAR',
] as const;
export type AiConversationIntentKind = typeof AI_CONVERSATION_INTENT_KINDS[number];
export type AiConversationIntent = Readonly<{
  schemaVersion: typeof AI_CONVERSATION_INTENT_SCHEMA;
  kind: AiConversationIntentKind;
  evidence?: string;
}>;

/** Optional advisory metadata; a model quote never grants a business write. */
export function decodeAiConversationIntent(raw: unknown): AiConversationIntent | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const value = raw as Record<string, unknown>;
  if ((Object.keys(value).length !== 2 && Object.keys(value).length !== 3)
    || !['schemaVersion', 'kind'].every(key => Object.hasOwn(value, key))
    || value.schemaVersion !== AI_CONVERSATION_INTENT_SCHEMA
    || !AI_CONVERSATION_INTENT_KINDS.includes(value.kind as AiConversationIntentKind)
    || Object.keys(value).some(key => !['schemaVersion', 'kind', 'evidence'].includes(key))
    || (Object.hasOwn(value, 'evidence') && (typeof value.evidence !== 'string' || value.evidence.length > 500
      || /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/.test(value.evidence)))) return null;
  return { schemaVersion: AI_CONVERSATION_INTENT_SCHEMA, kind: value.kind as AiConversationIntentKind,
    ...(Object.hasOwn(value, 'evidence') ? { evidence: value.evidence as string } : {}) };
}
