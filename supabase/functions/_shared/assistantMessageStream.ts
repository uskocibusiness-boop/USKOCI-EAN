/** Incremental, bounded reader of the top-level `assistantMessage` JSON string in a
 * streamed provider response. It admits the preceding safety/action header, never returns raw JSON
 * and never splits a UTF-16 surrogate pair across deltas. The decoded concatenation
 * of all deltas equals `JSON.parse(raw).assistantMessage` for a valid response.
 * Early prose is provisional; SQL and the final receipt own the durable message. */
export const ASSISTANT_MESSAGE_MAX_CHARS = 1200;

const SIMPLE_ESCAPES: Record<string, string> = { '"': '"', '\\': '\\', '/': '/', b: '\b', f: '\f', n: '\n', r: '\r', t: '\t' };
// Same closed set as the final validator: TAB/LF/CR may be escaped, other C0/DEL may not.
const FORBIDDEN_DECODED = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/;

export function createAssistantMessageExtractor(maxChars = ASSISTANT_MESSAGE_MAX_CHARS) {
  let depth = 0, inString = false, stringIsKey = false, escape = false;
  let key = '', currentKey: string | null = null, expectingValue = false;
  let capturing = false, done = false, unicode: string | null = null;
  let pendingHigh = '', length = 0;
  let prefix = '', keyStart = 0, previewAllowed = false;
  const invalid = () => { throw new Error('AI_STREAM_INVALID'); };

  const decodedUnit = (unit: string, out: string[]) => {
    const code = unit.charCodeAt(0);
    if (pendingHigh) {
      const high = pendingHigh; pendingHigh = '';
      if (code >= 0xdc00 && code <= 0xdfff) { out.push(high + unit); length += 2; return; }
      // A lone high surrogate stays exactly as the provider decoded it; display
      // code withholds it. Changing it here would contradict JSON.parse.
      out.push(high); length += 1;
    }
    if (code >= 0xd800 && code <= 0xdbff) { pendingHigh = unit; return; }
    if (FORBIDDEN_DECODED.test(unit)) invalid();
    out.push(unit); length += 1;
  };

  /** Returns newly decoded assistantMessage text (possibly empty). */
  const push = (chunk: string): string => {
    if (done || !chunk) return '';
    const out: string[] = [];
    for (let i = 0; i < chunk.length && !done; i++) {
      const char = chunk[i];
      // Only the already completed top-level fields before assistantMessage
      // may admit a preview. Older frozen requests with prose first stay buffered.
      if (!capturing) {
        if (!inString && char === '"' && depth === 1 && !expectingValue) keyStart = prefix.length;
        if (!inString && char === '"' && depth === 1 && expectingValue && currentKey === 'assistantMessage') {
          try {
            const header = JSON.parse(prefix.slice(0, keyStart).replace(/,\s*$/, '') + '}');
            previewAllowed = ['ALLOW', 'CLARIFY'].includes(header.safety) && header.claimsUnperformedAction === false;
          } catch { /* Incomplete/old headers cannot authorize early prose. */ }
          prefix = '';
        } else {
          prefix += char;
          if (prefix.length > 131072) invalid();
        }
      }
      if (inString) {
        if (unicode !== null) {
          if (!/^[0-9a-f]$/i.test(char)) invalid();
          unicode += char;
          if (unicode.length === 4) {
            const unit = String.fromCharCode(parseInt(unicode, 16)); unicode = null;
            if (capturing) decodedUnit(unit, out); else if (stringIsKey) key += unit;
          }
          continue;
        }
        if (escape) {
          escape = false;
          if (char === 'u') { unicode = ''; continue; }
          if (!Object.hasOwn(SIMPLE_ESCAPES, char)) invalid();
          if (capturing) decodedUnit(SIMPLE_ESCAPES[char], out); else if (stringIsKey) key += SIMPLE_ESCAPES[char];
          continue;
        }
        if (char === '\\') { escape = true; continue; }
        if (char === '"') {
          inString = false;
          if (capturing) {
            if (pendingHigh) { out.push(pendingHigh); length += 1; pendingHigh = ''; }
            capturing = false; done = true;
          } else if (stringIsKey) currentKey = key;
          continue;
        }
        if (char.charCodeAt(0) < 32) invalid();
        if (capturing) decodedUnit(char, out); else if (stringIsKey) key += char;
        if (length > maxChars) invalid();
        continue;
      }
      if (char === '"') {
        inString = true; escape = false; unicode = null;
        capturing = depth === 1 && expectingValue && currentKey === 'assistantMessage';
        stringIsKey = depth === 1 && !expectingValue;
        if (stringIsKey) key = '';
        continue;
      }
      if (char === '{' || char === '[') depth++;
      else if (char === '}' || char === ']') { depth--; if (depth < 0) invalid(); }
      else if (depth === 1 && char === ':') expectingValue = true;
      else if (depth === 1 && char === ',') { currentKey = null; expectingValue = false; }
    }
    if (length > maxChars) invalid();
    return out.join('');
  };
  return { push, complete: () => done, previewAllowed: () => previewAllowed };
}

/** Compatibility helper: the decoded prefix of assistantMessage in `input`. */
export function assistantMessagePrefix(input: string): string {
  const extractor = createAssistantMessageExtractor();
  return extractor.push(input);
}
