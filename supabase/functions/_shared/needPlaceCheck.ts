// Owner, 17.12.2026: when the conversation names a place, the server looks it up the way the map will, before the reply
// is final. A place the map cannot find is said in the conversation ("nisam pronašao ...") with a request for a street,
// neighbourhood or nearby landmark, instead of "check the map below" over an empty map. Found places change nothing.
// The submitted place text and the provider key never enter logs or errors.
declare const Deno: { env: { get(name: string): string | undefined } };
import { placeSlots, slotSeed } from '../../../src/contracts/placeReadiness.ts';
import { interviewGenerationConfig, type GeminiUsage } from './geminiTaskStream.ts';

const SLOT_WORD: Record<string, string> = { start: 'polazište', end: 'odredište', serviceArea: 'područje' };
const slotWord = (slot: string, mode: string) => slot === 'start' && mode !== 'POINT_TO_POINT' && mode !== 'MULTI_STOP'
  ? 'mesto zadatka' : SLOT_WORD[slot] ?? 'usputna stanica';

export type UnfoundPlace = { slot: string; word: string; text: string };

/** 'FOUND' | 'NOT_FOUND' | 'UNKNOWN' (provider unavailable: say nothing rather than a wrong "not found"). */
async function lookup(text: string, country: string, signal: AbortSignal): Promise<'FOUND' | 'NOT_FOUND' | 'UNKNOWN'> {
  const token = Deno.env.get('LOCATIONIQ_ACCESS_TOKEN');
  if (!token || !/^[\x21-\x7e]{1,4096}$/.test(token)) return 'UNKNOWN';
  const url = new URL('https://eu1.locationiq.com/v1/search');
  url.search = new URLSearchParams({ key: token, format: 'json', countrycodes: country.toLowerCase(), limit: '1', q: text }).toString();
  try {
    const response = await fetch(url, { headers: { Accept: 'application/json' }, signal: AbortSignal.any([signal, AbortSignal.timeout(4000)]) });
    if (response.status === 404) {
      const body = await response.json().catch(() => null);
      return body && body.error === 'Unable to geocode' ? 'NOT_FOUND' : 'UNKNOWN';
    }
    if (!response.ok) { await response.body?.cancel(); return 'UNKNOWN'; }
    const rows = await response.json().catch(() => null);
    return Array.isArray(rows) ? (rows.length ? 'FOUND' : 'NOT_FOUND') : 'UNKNOWN';
  } catch { return 'UNKNOWN'; }
}

/** The points of the new place whose search text changed in this turn and that the map will not find. */
export async function unfoundPlaces(next: any, prior: any, exactAddress: string | null, country: string, signal: AbortSignal)
  : Promise<UnfoundPlace[]> {
  if (!next || typeof next !== 'object' || next.mode === 'REMOTE') return [];
  let slots: string[];
  try { slots = placeSlots(next); } catch { return []; }
  const value = (geography: any) => ({ geography, exactAddress, taskCountryCode: country }) as any;
  const changed = slots.map(slot => ({ slot, text: slotSeed(slot as any, value(next)).trim(),
    before: prior ? slotSeed(slot as any, value(prior)).trim() : '' }))
    .filter(row => row.text && row.text !== row.before).slice(0, 4);
  const results = await Promise.all(changed.map(async row => ({ ...row, found: await lookup(row.text, country, signal) })));
  return results.filter(row => row.found === 'NOT_FOUND').map(row => ({ slot: row.slot, word: slotWord(row.slot, String(next.mode)), text: row.text }));
}

/** A replacement reply in Gemini's own words (the map has nothing to confirm yet); null when the provider does not answer (the caller then uses one plain sentence). */
export async function placeNotFoundReply(key: string, model: string, userText: string, firstReply: string, missing: UnfoundPlace[],
  signal: AbortSignal, onUsage: (usage: GeminiUsage) => void): Promise<string | null> {
  const list = missing.map(place => `${place.word}: „${place.text}”`).join('; ');
  const body = {
    systemInstruction: { parts: [{ text: 'Vi ste USKOČI asistent. Pišete kratko, prirodno, na srpskom (latinica, osim ako korisnik piše ćirilicom), sa oslovljavanjem Vi/Vam/Vas.' }] },
    contents: [
      { role: 'user', parts: [{ text: userText.slice(0, 2000) }] },
      { role: 'model', parts: [{ text: firstReply.slice(0, 2000) }] },
      { role: 'user', parts: [{ text: `[Rezultat pretrage mape, nije poruka korisnika] Na mapi nije pronađeno: ${list}. Napišite ceo novi odgovor koji zamenjuje Vaš prethodni: jednom kratkom rečenicom recite šta ste razumeli o poslu, zatim da to mesto niste pronašli na mapi, i zamolite za ulicu i broj, naselje ili poznat objekat u blizini (ili da sam označi tačku na mapi). Ne postavljajte druga pitanja i ne tražite potvrdu mape.` }] },
    ],
    generationConfig: { ...interviewGenerationConfig('MINIMAL'), maxOutputTokens: 300, responseMimeType: 'text/plain' },
  };
  try {
    const response = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`, {
      method: 'POST', headers: { 'x-goog-api-key': key, 'Content-Type': 'application/json' }, body: JSON.stringify(body),
      signal: AbortSignal.any([signal, AbortSignal.timeout(8000)]),
    });
    if (!response.ok) { await response.body?.cancel(); return null; }
    const payload = await response.json();
    const usage = payload?.usageMetadata;
    if (usage) onUsage({ promptTokens: usage.promptTokenCount ?? 0, outputTokens: usage.candidatesTokenCount ?? 0, totalTokens: usage.totalTokenCount ?? 0 });
    const candidate = payload?.candidates?.[0];
    if (candidate?.finishReason && candidate.finishReason !== 'STOP') return null;
    const text = (candidate?.content?.parts ?? []).map((part: any) => typeof part?.text === 'string' ? part.text : '').join('').trim();
    return text && text.length <= 600 && !/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/.test(text) ? text : null;
  } catch { return null; }
}

export const placeNotFoundFallback = (missing: UnfoundPlace[]) =>
  `${missing.length === 1 ? `Mesto „${missing[0].text}” nisam pronašao` : `Mesta ${missing.map(place => `„${place.text}”`).join(' i ')} nisam pronašao`} na mapi. Možete li navesti ulicu i broj, naselje ili poznat objekat u blizini? Tačku možete i sami označiti na mapi.`;
