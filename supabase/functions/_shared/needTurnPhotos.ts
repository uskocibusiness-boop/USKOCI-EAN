/**
 * Task photographs Gemini has not seen yet (owner, 16.12.2026): the photos the person added to the task since their
 * previous message go with this message, once, so Gemini can recognise the thing, the appliance or the visible
 * problem. Photos are an optional help: when they cannot be read, the message goes without them.
 */
const MAX_PHOTOS = 3;
const MAX_BYTES = 5 * 1024 * 1024;
const PATH = /^([0-9a-f-]{36})\/v5\/[0-9a-f-]{36}\/[0-9a-f]{64}\.jpg$/;

type Version = { fact_value: unknown; created_at: string; superseded_at: string | null };
const paths = (value: unknown): string[] => Array.isArray(value) ? value.filter((v): v is string => typeof v === 'string') : [];

function base64(bytes: Uint8Array): string {
  let binary = '';
  for (let offset = 0; offset < bytes.length; offset += 32768) binary += String.fromCharCode(...bytes.subarray(offset, offset + 32768));
  return btoa(binary);
}

/** The photos in `current` that were not on the task when the person sent the previous message. */
export function photosAddedSince(current: readonly string[], versions: readonly Version[], previousMessageAt: string | null): string[] {
  if (!previousMessageAt) return [...current];
  const at = Date.parse(previousMessageAt);
  const before = versions.find(v => Date.parse(v.created_at) <= at && (v.superseded_at === null || Date.parse(v.superseded_at) > at));
  const seen = new Set(paths(before?.fact_value));
  return current.filter(path => !seen.has(path));
}

export async function newTaskPhotoParts(input: {
  supabaseUrl: string; serviceKey: string; accountId: string; conversationId: string; signal?: AbortSignal;
}): Promise<{ inlineData: { mimeType: 'image/jpeg'; data: string } }[]> {
  const headers = { apikey: input.serviceKey, Authorization: `Bearer ${input.serviceKey}` };
  const rest = (query: string) => fetch(`${input.supabaseUrl}/rest/v1/${query}`, { headers, signal: input.signal })
    .then(r => r.ok ? r.json() : Promise.reject(new Error('PHOTO_CONTEXT_UNAVAILABLE')));
  try {
    const id = encodeURIComponent(input.conversationId);
    // A turn is stored when its answer completes, so the newest stored person's message is the previous one Gemini saw.
    const [messages, versions] = await Promise.all([
      rest(`ai_messages?conversation_id=eq.${id}&role=eq.USER&select=created_at&order=sequence_no.desc&limit=1`),
      rest(`ai_structured_facts?conversation_id=eq.${id}&fact_key=eq.need.public_photo_paths&select=fact_value,created_at,superseded_at&order=created_at.desc&limit=50`),
    ]);
    // The turn context leaves the photo paths out on purpose; they are read here, for this one use.
    const all: Version[] = Array.isArray(versions) ? versions : [];
    const current = paths(all.find(v => v.superseded_at === null)?.fact_value).filter(path => PATH.exec(path)?.[1] === input.accountId);
    if (!current.length) return [];
    const previous = Array.isArray(messages) && messages.length ? String(messages[0].created_at) : null;
    const fresh = photosAddedSince(current, all, previous).slice(-MAX_PHOTOS);
    const parts = await Promise.all(fresh.map(async path => {
      const r = await fetch(`${input.supabaseUrl}/storage/v1/object/profile-media/${path}`, { headers, signal: input.signal });
      if (!r.ok) throw new Error('PHOTO_UNAVAILABLE');
      const bytes = new Uint8Array(await r.arrayBuffer());
      if (!bytes.length || bytes.length > MAX_BYTES) throw new Error('PHOTO_UNAVAILABLE');
      return { inlineData: { mimeType: 'image/jpeg' as const, data: base64(bytes) } };
    }));
    return parts;
  } catch {
    if (input.signal?.aborted) throw new Error('CANCELLED');
    console.warn('AI_TASK_PHOTOS_SKIPPED');
    return [];
  }
}
