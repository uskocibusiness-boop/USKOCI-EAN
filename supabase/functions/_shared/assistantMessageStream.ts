/** Incremental, bounded reader of the top-level `assistantMessage` JSON string in a
 * streamed provider response. It never parses other values, never returns raw JSON
 * and never splits a UTF-16 surrogate pair across deltas. The decoded concatenation
 * of all deltas equals `JSON.parse(raw).assistantMessage` for a valid response.
 * This is only provisional display input: guards, SQL and the final receipt own the
 * canonical message. */
export const ASSISTANT_MESSAGE_MAX_CHARS = 1200;

const SIMPLE_ESCAPES: Record<string, string> = { '"': '"', '\\': '\\', '/': '/', b: '\b', f: '\f', n: '\n', r: '\r', t: '\t' };
// Same closed set as the final validator: TAB/LF/CR may be escaped, other C0/DEL may not.
const FORBIDDEN_DECODED = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/;

export function createAssistantMessageExtractor(maxChars = ASSISTANT_MESSAGE_MAX_CHARS) {
  let depth = 0, inString = false, stringIsKey = false, escape = false;
  let key = '', currentKey: string | null = null, expectingValue = false;
  let capturing = false, done = false, unicode: string | null = null;
  let pendingHigh = '', length = 0;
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
  return { push, complete: () => done };
}

/** Compatibility helper: the decoded prefix of assistantMessage in `input`. */
export function assistantMessagePrefix(input: string): string {
  const extractor = createAssistantMessageExtractor();
  return extractor.push(input);
}

// Provisional text is never authoritative. The final receipt replaces it.
// Keep an unfinished word off screen so a split completion claim cannot appear
// before the server has confirmed Save or Publish.
const COMPLETED_CLAIM = /objavlj|објављ|sačuvan|sacuvan|сачуван|aktivir|активир/iu;
const SPACE = /\s/u;

/** Converts raw assistantMessage deltas into provisional display deltas.
 * Only complete whitespace-terminated words are released. The unfinished
 * suffix protects against a completion claim split across provider chunks;
 * no comparison of prices, times or addresses delays the reply. */
export function createProvisionalTextGate(maxChars?: number) {
  let all = '', emitted = 0, closed = false;
  maxChars ??= ASSISTANT_MESSAGE_MAX_CHARS;
  return {
    push(delta: string): string {
      if (closed || typeof delta !== 'string' || !delta) return '';
      all += delta;
      if (all.length > maxChars || FORBIDDEN_DECODED.test(all)) { closed = true; return ''; }
      if (COMPLETED_CLAIM.test(all)) { closed = true; return ''; }
      let end = -1;
      for (let i = all.length - 1; i >= emitted; i--) if (SPACE.test(all[i])) { end = i + 1; break; }
      if (end <= emitted) return '';
      const out = all.slice(emitted, end); emitted = end;
      return out;
    },
    /** Only a closing assistantMessage quote releases the unfinished tail. */
    flush(): string {
      if (closed || emitted >= all.length) return '';
      const tail = all.slice(emitted);
      emitted = all.length;
      return tail;
    },
    closed: () => closed,
  };
}

/** Identical delivery policy for both interviews. A disconnect stops preview,
 * not the already-dispatched paid turn. A completed assistant string releases
 * its final word while the provider is still emitting structured facts. */
export function createProvisionalTextRelay(input: {
  enabled: boolean; current: () => boolean;
  recordFirstText: (delta: string) => void; emit: (text: string) => void;
}) {
  const gate = input.enabled ? createProvisionalTextGate() : null;
  let completed = false;
  const emit = (text: string) => { if (text && input.current()) input.emit(text); };
  return {
    onText(delta: string) {
      input.recordFirstText(delta);
      if (!gate || completed || !input.current()) return;
      emit(gate.push(delta));
    },
    onTextComplete() {
      if (completed) return;
      completed = true;
      if (gate && input.current()) emit(gate.flush());
    },
  };
}
