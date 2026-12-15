type Rpc = (name: string, args: Record<string, unknown>, signal?: AbortSignal, timeout?: number) => Promise<{ ok: boolean; data: any }>;

/** Compatibility endpoint for old clients. SQL already saved the pin; this
 * operation reads its technical state without an AI call or invented reply. */
export async function confirmedPinEvent(input: {
  rpc: Rpc; accountId: string; conversationId: string; revision: string; signal?: AbortSignal;
}): Promise<{ status: number; body: Record<string, unknown> }> {
  let read;
  try { read = await input.rpc('rpc_ai_confirmed_pin_context_service', {
    p_account_id: input.accountId, p_conversation_id: input.conversationId, p_location_revision: input.revision,
  }, input.signal); }
  catch { return { status: 502, body: { code: 'PIN_EVENT_READ_FAILED' } }; }
  if (!read.ok) return { status: read.data?.message === 'PIN_EVENT_STALE' ? 409 : 502,
    body: { code: read.data?.message === 'PIN_EVENT_STALE' ? 'PIN_EVENT_STALE' : 'PIN_EVENT_READ_FAILED' } };
  if (read.data?.state === 'DONE' && typeof read.data.assistantMessageId === 'string')
    return { status: 200, body: { state: 'DONE', assistantMessageId: read.data.assistantMessageId, authoritative: true } };
  if (read.data?.locationRevision !== input.revision) return { status: 503, body: { code: 'PIN_EVENT_UNAVAILABLE' } };
  if (read.data.state === 'SETTLED') return { status: 200,
    body: { state: 'SETTLED', locationRevision: input.revision, authoritative: true, message: 'Lokacija je sačuvana.' } };
  if (read.data.state === 'NEEDS_CONVERSATION') return { status: 409,
    body: { state: 'NEEDS_CONVERSATION', code: 'PIN_EVENT_NEEDS_CONVERSATION', locationRevision: input.revision,
      authoritative: true, message: 'Lokacija je sačuvana. Nastavite razgovor da pripremimo opis prema novoj lokaciji.' } };
  return { status: 503, body: { code: 'PIN_EVENT_UNAVAILABLE' } };
}
