import { reserveAiTestBudget } from './aiTestBudget.ts';
import { geminiRequestBody } from './geminiTaskStream.ts';
import { technicalReplyOperationId } from './technicalResultReply.ts';

type Rpc = (name: string, args: Record<string, unknown>, signal?: AbortSignal, timeout?: number) => Promise<{ ok: boolean; data: any }>;
type Context = { state: 'READY'; contextHash: string; history: { role: string; body: string }[];
  geography: unknown; previousGeography: unknown; confirmedSlots: string[] };
const digest = (value: unknown): value is string => typeof value === 'string' && /^[0-9a-f]{64}$/.test(value);
const safeText = (value: unknown, max: number): value is string => typeof value === 'string' && value.trim().length > 0
  && value.length <= max && !/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/.test(value);

/** A typed server result for one confirmed pin; no USER message or coordinates enter the model history. */
export async function confirmedPinEvent(input: {
  rpc: Rpc; supabaseUrl: string; serviceRoleKey: string; accountId: string; conversationId: string; revision: string;
  apiKey: string; model: string; signal?: AbortSignal;
  recordUsage?: (operationId: string, usage: { promptTokens: number; outputTokens: number; totalTokens: number }) => void;
  fetcher?: typeof fetch;
}): Promise<{ status: number; body: Record<string, unknown> }> {
  const args = { p_account_id: input.accountId, p_conversation_id: input.conversationId, p_location_revision: input.revision };
  const read = await input.rpc('rpc_ai_confirmed_pin_context_service', args, input.signal);
  if (!read.ok) return { status: read.data?.message === 'PIN_EVENT_STALE' ? 409 : 502,
    body: { code: read.data?.message === 'PIN_EVENT_STALE' ? 'PIN_EVENT_STALE' : 'PIN_EVENT_READ_FAILED' } };
  if (read.data?.state === 'DONE' && typeof read.data.assistantMessageId === 'string')
    return { status: 200, body: { state: 'DONE', assistantMessageId: read.data.assistantMessageId, authoritative: true } };
  const context = read.data as Context;
  if (context?.state !== 'READY' || !digest(context.contextHash) || !Array.isArray(context.history)
    || !Array.isArray(context.confirmedSlots) || !context.confirmedSlots.every(slot => typeof slot === 'string')
    || !context.geography || typeof context.geography !== 'object' || !input.apiKey || !input.model)
    return { status: 503, body: { code: 'PIN_EVENT_UNAVAILABLE' } };
  const operationId = await technicalReplyOperationId(input.conversationId, `CONFIRMED_PIN:${input.revision}`);
  const reserved = await reserveAiTestBudget({ supabaseUrl: input.supabaseUrl, serviceRoleKey: input.serviceRoleKey,
    accountId: input.accountId, operationId, kind: 'LLM', signal: input.signal });
  if (!reserved.admitted || reserved.replay || !reserved.reservationId)
    return { status: 503, body: { code: 'PIN_EVENT_UNAVAILABLE' } };
  const recent = context.history.filter(row => (row.role === 'USER' || row.role === 'ASSISTANT') && safeText(row.body, 4000)).slice(-6);
  const request = geminiRequestBody(JSON.stringify({
    systemInstruction: { parts: [{ text: 'Vi ste USKOČI asistent u razgovoru o zadatku. Korisnik je upravo ručno potvrdio pin na mapi. '
      + 'Server je već u jednoj operaciji sačuvao javno mesto, privatnu adresu i tačku. To je stvaran tehnički događaj, a ne korisnička poruka. '
      + 'Kratko i prirodno potvrdite novo javno mesto na srpskom latinicom, sa Vi/Vam/Vas. Ne postavljajte pitanje samo zbog ovog tehničkog događaja. '
      + 'Ne tvrdite da je zadatak objavljen. Privatna adresa i koordinate nisu deo ovog događaja. '
      + 'Ne menjajte niti predlažite druge činjenice zadatka. Ne izmišljajte cenu, termin, broj ljudi, adresu ili nova svojstva zadatka.\n'
      + JSON.stringify({ event: 'CONFIRMED_PIN', previousPublicGeography: context.previousGeography,
        currentPublicGeography: context.geography, confirmedSlots: context.confirmedSlots }) }] },
    contents: recent.map(row => ({ role: row.role === 'USER' ? 'user' : 'model', parts: [{ text: row.body.slice(0, 2000) }] })),
    generationConfig: { maxOutputTokens: 512, temperature: 0.3, responseMimeType: 'application/json',
      responseSchema: { type: 'OBJECT', properties: { assistantMessage: { type: 'STRING' } }, required: ['assistantMessage'] } },
  }));
  const timeout = new AbortController(), timer = setTimeout(() => timeout.abort(), 12_000);
  const abort = () => timeout.abort(); input.signal?.addEventListener('abort', abort, { once: true });
  try {
    const provider = await (input.fetcher ?? fetch)(`https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(input.model)}:generateContent`,
      { method: 'POST', headers: { 'Content-Type': 'application/json', 'x-goog-api-key': input.apiKey }, body: request, signal: timeout.signal });
    if (!provider.ok) return { status: 502, body: { code: 'PIN_EVENT_PROVIDER_FAILED' } };
    const data = await provider.json();
    const usage = data?.usageMetadata;
    if (usage && Number.isSafeInteger(usage.promptTokenCount) && Number.isSafeInteger(usage.candidatesTokenCount))
      input.recordUsage?.(operationId, { promptTokens: usage.promptTokenCount, outputTokens: usage.candidatesTokenCount,
        totalTokens: Number.isSafeInteger(usage.totalTokenCount) ? usage.totalTokenCount : usage.promptTokenCount + usage.candidatesTokenCount });
    const raw = data?.candidates?.[0]?.content?.parts?.map((part: { text?: unknown }) => typeof part?.text === 'string' ? part.text : '').join('');
    const answer = JSON.parse(String(raw ?? ''));
    if (!safeText(answer?.assistantMessage, 1000))
      return { status: 502, body: { code: 'PIN_EVENT_RESPONSE_INVALID' } };
    const completed = await input.rpc('rpc_ai_complete_confirmed_pin_event_service', { ...args,
      p_context_hash: context.contextHash, p_assistant_message: answer.assistantMessage.trim() }, undefined);
    if (!completed.ok || completed.data?.state !== 'DONE' || typeof completed.data.assistantMessageId !== 'string')
      return { status: completed.data?.message === 'PIN_EVENT_STALE' ? 409 : 502,
        body: { code: completed.data?.message === 'PIN_EVENT_STALE' ? 'PIN_EVENT_STALE' : 'PIN_EVENT_WRITE_FAILED' } };
    return { status: 200, body: { state: 'DONE', assistantMessageId: completed.data.assistantMessageId, authoritative: true } };
  } catch { return { status: 502, body: { code: 'PIN_EVENT_PROVIDER_FAILED' } }; }
  finally { clearTimeout(timer); input.signal?.removeEventListener('abort', abort); }
}
