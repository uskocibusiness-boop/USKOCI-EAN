import type { AgreementChangeSnapshot } from '../../data/agreementClientService';
import { positiveInteger, record, uuid } from '../../data/serverReceipt';

/**
 * Owner, 16.12.2026 (V30): a Dogovor has no formal change proposals; details are agreed in messages. The one command of this
 * screen is cancelling, and its journal keeps the cancel exactly as it was reviewed across a restart or a lost answer.
 */
export type AgreementActionCommand = { kind: 'CANCEL'; agreementId: string; version: number; reason: string };
export type AgreementActionJournal = { version: 1; kind: 'CANCEL'; agreementId: string;
  agreementVersion: number; payloadHash: string; clientRequestId: null; proposalId: null; accept: null };
const clean = (value: string) => value.trim().normalize('NFC');
export function normalizeAgreementCommand(command: AgreementActionCommand): AgreementActionCommand {
  return { ...command, reason: clean(command.reason) };
}
/** SHA-256 for bounded local command comparison, not authentication. No native
 * dependency, file, network, provider, or plaintext persistence is involved. */
export function agreementPayloadHash(input: string): string {
  if (input.length > 25000) throw new Error('COMMAND_TOO_LARGE');
  const utf8 = encodeURIComponent(input), bytes: number[] = [];
  for (let i = 0; i < utf8.length; i++) {
    if (utf8[i] === '%') { bytes.push(parseInt(utf8.slice(i + 1, i + 3), 16)); i += 2; }
    else bytes.push(utf8.charCodeAt(i));
  }
  const count = Math.ceil((bytes.length + 9) / 64) * 64, data = new Uint8Array(count); data.set(bytes); data[bytes.length] = 128;
  const end = new DataView(data.buffer); end.setUint32(count - 8, Math.floor(bytes.length * 8 / 4294967296)); end.setUint32(count - 4, bytes.length * 8);
  const constants = [0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
    0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,0xe49b69c1,0xefbe4786,
    0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,
    0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,
    0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
    0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,
    0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2];
  const h = [0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19], w = new Int32Array(64);
  const rotate = (value: number, bits: number) => (value >>> bits) | (value << (32 - bits));
  for (let offset = 0; offset < count; offset += 64) {
    for (let i = 0; i < 16; i++) w[i] = end.getInt32(offset + i * 4);
    for (let i = 16; i < 64; i++) w[i] = (w[i - 16] + (rotate(w[i - 15],7) ^ rotate(w[i - 15],18) ^ (w[i - 15] >>> 3))
      + w[i - 7] + (rotate(w[i - 2],17) ^ rotate(w[i - 2],19) ^ (w[i - 2] >>> 10))) | 0;
    let [a,b,c,d,e,f,g,j] = h;
    for (let i = 0; i < 64; i++) {
      const t1 = (j + (rotate(e,6) ^ rotate(e,11) ^ rotate(e,25)) + ((e & f) ^ (~e & g)) + constants[i] + w[i]) | 0;
      const t2 = ((rotate(a,2) ^ rotate(a,13) ^ rotate(a,22)) + ((a & b) ^ (a & c) ^ (b & c))) | 0;
      j=g;g=f;f=e;e=(d+t1)|0;d=c;c=b;b=a;a=(t1+t2)|0;
    }
    for (const [i,value] of [a,b,c,d,e,f,g,j].entries()) h[i] = (h[i] + value) | 0;
  }
  return h.map(value => (value >>> 0).toString(16).padStart(8, '0')).join('');
}
export function journalFor(command: AgreementActionCommand): AgreementActionJournal {
  const c = normalizeAgreementCommand(command);
  return { version: 1, kind: 'CANCEL', agreementId: c.agreementId, agreementVersion: c.version,
    payloadHash: agreementPayloadHash(JSON.stringify(c)), clientRequestId: null, proposalId: null, accept: null };
}
export function parseJournal(raw: string, agreementId: string): AgreementActionJournal {
  if (raw.length > 2048) throw new Error('INVALID_JOURNAL');
  const row = record(JSON.parse(raw)), keys = ['version','kind','agreementId','agreementVersion','payloadHash','clientRequestId','proposalId','accept'];
  // A journal of a retired kind (a change proposal) is not one of this screen's commands any more.
  if (!row || Object.keys(row).length !== keys.length || !keys.every(key => Object.hasOwn(row, key)) || row.version !== 1
    || row.agreementId !== agreementId || !uuid(agreementId) || !positiveInteger(row.agreementVersion)
    || typeof row.payloadHash !== 'string' || !/^[a-f0-9]{64}$/.test(row.payloadHash) || row.kind !== 'CANCEL'
    || row.clientRequestId !== null || row.proposalId !== null || row.accept !== null) throw new Error('INVALID_JOURNAL');
  return Object.fromEntries(keys.map(key => [key, row[key]])) as AgreementActionJournal;
}
export function permits(snapshot: AgreementChangeSnapshot, command: AgreementActionCommand, accountId: string): boolean {
  if (snapshot.actions.accountId !== accountId || !snapshot.actions.authoritative) return false;
  return snapshot.actions.canCancel && command.agreementId === snapshot.agreementId && command.version === snapshot.agreementVersion;
}
