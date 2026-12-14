import { reserveAiTestBudget } from './aiTestBudget.ts';
import { geminiRequestBody } from './geminiTaskStream.ts';
import { technicalReplyOperationId } from './technicalResultReply.ts';
import { scrubPublicText } from './publicTextPrivacy.mjs';

type Rpc = (name: string, args: Record<string, unknown>, signal?: AbortSignal, timeout?: number) => Promise<{ ok: boolean; data: any }>;
type Context = { state: 'READY'; contextHash: string; history: { role: string; body: string }[];
  geography: unknown; previousGeography: unknown; confirmedSlots: string[]; title: string | null; description: string | null;
  requiresExplicitRetry?: boolean };
type Prepared = { state: 'PREPARED'; contextHash: string; assistantMessage: string;
  titleDepends: boolean; title: string | null; descriptionDepends: boolean; description: string | null };
const digest = (value: unknown): value is string => typeof value === 'string' && /^[0-9a-f]{64}$/.test(value);
const safeText = (value: unknown, max: number): value is string => typeof value === 'string' && value.trim().length > 0
  && value.length <= max && !/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/.test(value);

// SQL permits a title/description rewrite only when prior geography exists
// and differs. No existing public copy also means nothing can be rewritten.
// A changed geography with existing text stays on the semantic path; do not
// guess Serbian inflection, route meaning or whether the copy is independent.
function pinDoesNotNeedSemanticRewrite(context: Context): boolean {
  return context.previousGeography === null
    || JSON.stringify(context.previousGeography) === JSON.stringify(context.geography)
    || (context.title === null && context.description === null);
}

/** A typed server result for one confirmed pin; no USER message or coordinates enter the model history. */
export async function confirmedPinEvent(input: {
  rpc: Rpc; supabaseUrl: string; serviceRoleKey: string; accountId: string; conversationId: string; revision: string;
  apiKey: string; model: string; providerEnabled: boolean; signal?: AbortSignal; clientRequestId?: string;
  recordUsage?: (operationId: string, usage: { promptTokens: number; outputTokens: number; totalTokens: number }) => void;
  fetcher?: typeof fetch;
}): Promise<{ status: number; body: Record<string, unknown> }> {
  const args = { p_account_id: input.accountId, p_conversation_id: input.conversationId, p_location_revision: input.revision };
  const read = await input.rpc('rpc_ai_confirmed_pin_context_service', args, input.signal);
  if (!read.ok) return { status: read.data?.message === 'PIN_EVENT_STALE' ? 409 : 502,
    body: { code: read.data?.message === 'PIN_EVENT_STALE' ? 'PIN_EVENT_STALE' : 'PIN_EVENT_READ_FAILED' } };
  if (read.data?.state === 'DONE' && typeof read.data.assistantMessageId === 'string')
    return { status: 200, body: { state: 'DONE', assistantMessageId: read.data.assistantMessageId, authoritative: true } };
  const complete = async (prepared: Prepared): Promise<{ status: number; body: Record<string, unknown> }> => {
    try {
      const completed = await input.rpc('rpc_ai_complete_confirmed_pin_event_service', { ...args,
        p_context_hash: prepared.contextHash, p_assistant_message: prepared.assistantMessage,
        p_title_depends: prepared.titleDepends, p_title: prepared.title,
        p_description_depends: prepared.descriptionDepends, p_description: prepared.description }, undefined);
      if (!completed.ok || completed.data?.state !== 'DONE' || typeof completed.data.assistantMessageId !== 'string')
        return { status: completed.data?.message === 'PIN_EVENT_STALE' ? 409 : 502,
          body: { code: completed.data?.message === 'PIN_EVENT_STALE' ? 'PIN_EVENT_STALE' : 'PIN_EVENT_WRITE_FAILED' } };
      return { status: 200, body: { state: 'DONE', assistantMessageId: completed.data.assistantMessageId, authoritative: true } };
    } catch { return { status: 502, body: { code: 'PIN_EVENT_WRITE_FAILED' } }; }
  };
  // A prior provider answer was committed before its final fact/message write failed.
  // Replay exactly that answer; never reserve budget or call Gemini a second time.
  const completePrepared = async (saved: Prepared) => {
    if (!digest(saved.contextHash) || !safeText(saved.assistantMessage, 1000)
      || typeof saved.titleDepends !== 'boolean' || typeof saved.descriptionDepends !== 'boolean'
      || (saved.titleDepends ? !safeText(saved.title, 140) : saved.title !== null)
      || (saved.descriptionDepends ? !safeText(saved.description, 6000) : saved.description !== null))
      return { status: 503, body: { code: 'PIN_EVENT_UNAVAILABLE' } };
    return complete(saved);
  };
  if (read.data?.state === 'PREPARED') return completePrepared(read.data as Prepared);
  const context = read.data as Context;
  // An ordinary turn on this or another device can make an uncommitted answer
  // obsolete without changing the confirmed pin. Reading must neither discard
  // that result nor spend on a replacement: only the existing owned retry ID
  // may reserve a fresh attempt against the current SQL context.
  if (context?.requiresExplicitRetry === true && !input.clientRequestId)
    return { status: 409, body: { code: 'PIN_EVENT_STALE' } };
  if (context?.state !== 'READY' || !digest(context.contextHash) || !Array.isArray(context.history)
    || (context.requiresExplicitRetry !== undefined && typeof context.requiresExplicitRetry !== 'boolean')
    || !Array.isArray(context.confirmedSlots) || !context.confirmedSlots.every(slot => typeof slot === 'string')
    || !context.geography || typeof context.geography !== 'object')
    return { status: 503, body: { code: 'PIN_EVENT_UNAVAILABLE' } };
  const persistPrepared = async (prepared: Prepared): Promise<{ status: number; body: Record<string, unknown> }> => {
    // An earlier attempt may finish while an explicit retry is in flight. SQL
    // keeps the first durable answer; recover that winner without another model call.
    const recoverStored = async () => {
      try {
        const current = await input.rpc('rpc_ai_confirmed_pin_context_service', args, undefined);
        if (current.ok && current.data?.state === 'DONE' && typeof current.data.assistantMessageId === 'string')
          return { status: 200, body: { state: 'DONE', assistantMessageId: current.data.assistantMessageId, authoritative: true } };
        if (current.ok && current.data?.state === 'PREPARED') return completePrepared(current.data as Prepared);
      } catch { /* Keep the reservation and pending state for an owned retry. */ }
      return { status: 502, body: { code: 'PIN_EVENT_WRITE_FAILED' } };
    };
    let stored;
    try { stored = await input.rpc('rpc_ai_store_confirmed_pin_result_service', { ...args,
      p_context_hash: prepared.contextHash, p_assistant_message: prepared.assistantMessage,
      p_title_depends: prepared.titleDepends, p_title: prepared.title,
      p_description_depends: prepared.descriptionDepends, p_description: prepared.description }, undefined); }
    catch { return recoverStored(); }
    if (!stored.ok && stored.data?.message === 'PIN_EVENT_RESULT_CONFLICT') return recoverStored();
    if (!stored.ok || !['PREPARED', 'DONE'].includes(stored.data?.state))
      return { status: stored.data?.message === 'PIN_EVENT_STALE' ? 409 : 502,
        body: { code: stored.data?.message === 'PIN_EVENT_STALE' ? 'PIN_EVENT_STALE' : 'PIN_EVENT_WRITE_FAILED' } };
    if (stored.data.state === 'DONE' && typeof stored.data.assistantMessageId === 'string')
      return { status: 200, body: { state: 'DONE', assistantMessageId: stored.data.assistantMessageId, authoritative: true } };
    return complete(prepared);
  };
  // The pin and public location were already committed by the owned SQL writer.
  // Ordinary acknowledgement must not depend on a model or reserve its budget.
  if (pinDoesNotNeedSemanticRewrite(context)) {
    return persistPrepared({ state: 'PREPARED', contextHash: context.contextHash,
      assistantMessage: 'Potvrdili ste lokaciju na mapi.', titleDepends: false, title: null,
      descriptionDepends: false, description: null });
  }
  // Only a possible semantic correction needs the provider and budget admission.
  if (!input.providerEnabled || !input.apiKey || !input.model)
    return { status: 503, body: { code: 'AI_PROVIDER_NOT_CONFIGURED' } };
  // Only an explicit user retry introduces another operation. Its opaque ID is
  // retained by the client for transport recovery; earlier charges stay reserved.
  const operationId = await technicalReplyOperationId(input.conversationId,
    `CONFIRMED_PIN:${input.revision}${input.clientRequestId ? `:RETRY:${input.clientRequestId}` : ''}`);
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
      + 'Ako postojeći naslov ili opis zaista zavisi od PRETHODNOG javnog mesta, predložite najmanju potpunu ispravku baš tog polja, '
      + 'uklonite mesto iz javnog teksta jer je novo mesto već posebno prikazano iz potvrđene geografije. '
      + 'Za svako polje vratite zasebnu boolean procenu zavisnosti. Kada zavisnosti nema, vratite false i prazan string. '
      + 'Sačuvajte sav drugi smisao i činjenice doslovno; ne menjajte cenu, termin, broj ljudi, adresu ili svojstva zadatka. '
      + 'Nemojte menjati druga polja. Predlog će vlasnik ponovo videti u potpisanom pregledu.\n'
      + JSON.stringify({ event: 'CONFIRMED_PIN', previousPublicGeography: context.previousGeography,
        currentPublicGeography: context.geography, confirmedSlots: context.confirmedSlots,
        currentTitle: context.title, currentDescription: context.description }) }] },
    // The map pin is a new server-authoritative event, not a new chat USER message.
    // GenerateContent rejects requests ending with a model turn. Most real Need
    // conversations end in ASSISTANT, so history alone makes this paid call fail
    // immediately (HTTP 400) after its budget reservation. Append a request-local
    // synthetic *provider* user turn; never insert it into ai_messages or give it
    // private coordinates/address. The public before/after context stays above.
    contents: [
      ...recent.map(row => ({ role: row.role === 'USER' ? 'user' : 'model', parts: [{ text: row.body.slice(0, 2000) }] })),
      { role: 'user', parts: [{ text: '[USKOČI SERVER PIN EVENT — NOT A CHAT MESSAGE] A map pin was confirmed after the conversation. Respond only to the confirmed public place-change event and authorized title/description adjustment described in system instructions. Do not infer a new user request or claim that the task was published.' }] },
    ],
    generationConfig: { maxOutputTokens: 4096, temperature: 0.2, responseMimeType: 'application/json',
      responseSchema: { type: 'OBJECT', properties: { assistantMessage: { type: 'STRING' },
        titleDependsOnPreviousPlace: { type: 'BOOLEAN' }, title: { type: 'STRING' },
        descriptionDependsOnPreviousPlace: { type: 'BOOLEAN' }, description: { type: 'STRING' } },
        required: ['assistantMessage', 'titleDependsOnPreviousPlace', 'title', 'descriptionDependsOnPreviousPlace', 'description'] } },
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
    // A parseable JSON part is not a completed answer if Gemini stopped for
    // safety or output limits. Apply the same provider boundary as ordinary Need turns.
    if (data?.promptFeedback?.blockReason || !Array.isArray(data?.candidates) || data.candidates.length === 0
      || data.candidates.some((candidate: any) => candidate?.finishReason !== 'STOP'
      || candidate?.safetyRatings?.some((rating: any) => rating?.blocked === true)))
      return { status: 502, body: { code: 'PIN_EVENT_RESPONSE_INVALID' } };
    const raw = data?.candidates?.[0]?.content?.parts?.map((part: { text?: unknown }) => typeof part?.text === 'string' ? part.text : '').join('');
    const answer = JSON.parse(String(raw ?? ''));
    const titleDepends = answer?.titleDependsOnPreviousPlace === true;
    const descriptionDepends = answer?.descriptionDependsOnPreviousPlace === true;
    if (!safeText(answer?.assistantMessage, 1000)
      || typeof answer?.titleDependsOnPreviousPlace !== 'boolean' || typeof answer?.descriptionDependsOnPreviousPlace !== 'boolean'
      || typeof answer?.title !== 'string' || typeof answer?.description !== 'string'
      || (titleDepends && (!context.previousGeography || !safeText(context.title, 140) || !safeText(answer.title, 140)))
      || (descriptionDepends && (!context.previousGeography || !safeText(context.description, 6000) || !safeText(answer.description, 6000)))
      || (!titleDepends && answer.title !== '') || (!descriptionDepends && answer.description !== ''))
      return { status: 502, body: { code: 'PIN_EVENT_RESPONSE_INVALID' } };
    const title = titleDepends ? scrubPublicText(answer.title.trim()).text.trim() : null;
    const description = descriptionDepends ? scrubPublicText(answer.description.trim()).text.trim() : null;
    if (titleDepends && (!title || title.length > 140) || descriptionDepends && (!description || description.length > 6000))
      return { status: 502, body: { code: 'PIN_EVENT_RESPONSE_INVALID' } };
    const prepared: Prepared = { state: 'PREPARED', contextHash: context.contextHash,
      assistantMessage: answer.assistantMessage.trim(), titleDepends, title,
      descriptionDepends, description };
    return persistPrepared(prepared);
  } catch { return { status: 502, body: { code: 'PIN_EVENT_PROVIDER_FAILED' } }; }
  finally { clearTimeout(timer); input.signal?.removeEventListener('abort', abort); }
}
