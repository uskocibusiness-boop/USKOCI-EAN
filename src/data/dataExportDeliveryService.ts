import { fetch as exportFetch } from 'expo/fetch';
import { CryptoDigestAlgorithm, digest } from 'expo-crypto';
import { DATA_EXPORT_PART_BYTES, type DataExportDownloadRequest, type DataExportFile, type DataExportPreparation } from '../contracts/dataExport';
import { sesijaSada } from '../store/sesija';
import type { Ishod } from './ports';
import { failure, readOwnedResult, record, sameId, timestamp, uuid } from './serverReceipt';
import { supabaseKlijent } from './supabaseClient';

const codeSet = new Set(['POLICY_NOT_READY', 'BUSY', 'RETRY_REQUIRED', 'NOT_AVAILABLE']);
const changed = () => failure('AUTH_ACCOUNT_CHANGED', 'Nalog je promenjen. Ponovo otvorite izvoz podataka.');

export async function prepareExport(receiptId: string): Promise<Ishod<DataExportPreparation>> {
  if (!uuid(receiptId)) return failure('INVALID_RECEIPT_ID', 'Zahtev nije pronađen.');
  const identity = sesijaSada();
  if (!identity.user) return failure('AUTH_REQUIRED', 'Prijavite se da nastavite.');
  const account = { accountId: identity.user.id, accountRevision: identity.accountRevision };
  const current = () => sesijaSada().user?.id === account.accountId && sesijaSada().accountRevision === account.accountRevision;
  return readOwnedResult({
      account, write: true, timeoutMs: 55_000, errors: {}, fallback: 'DATA_EXPORT_PREPARE_UNCONFIRMED', invalid: 'DATA_EXPORT_INVALID_RESPONSE',
      request: async signal => {
        const client = supabaseKlijent();
        const session = await client.auth.getSession();
        if (session.error || !sameId(session.data.session?.user.id, account.accountId) || !session.data.session?.access_token
          || !current() || signal.aborted) throw new Error('EXPORT_SESSION_RETIRED');
        const result = await client.functions.invoke('uskoci-data-export-worker', {
          body: { action: 'prepare', receiptId }, headers: { Authorization: `Bearer ${session.data.session.access_token}` }, signal,
        });
        if (!current() || signal.aborted) throw new Error('EXPORT_SESSION_RETIRED');
        return result;
      },
      decode(raw): DataExportPreparation | null {
        const value = record(raw);
        if (!value || Object.keys(value).some(key => !['receiptId', 'kind', 'code'].includes(key)) || !sameId(value.receiptId, receiptId)
          || !['READY', 'PROCESSING', 'NOT_READY'].includes(String(value.kind))) return null;
        if (value.kind === 'NOT_READY' ? !codeSet.has(String(value.code)) : value.code !== undefined) return null;
        return value as unknown as DataExportPreparation;
      },
    });
}

/** Lazy sequential delivery. No complete export is retained in the JS heap or app cache. */
export async function downloadExport(input: DataExportDownloadRequest, signal?: AbortSignal): Promise<Ishod<DataExportFile>> {
  const command = { receiptId: input?.receiptId, artifactGeneration: input?.artifactGeneration,
    artifactExpiresAt: input?.artifactExpiresAt, byteLength: input?.byteLength, sha256: input?.sha256, md5: input?.md5 };
  if (!uuid(command.receiptId) || !uuid(command.artifactGeneration) || !timestamp(command.artifactExpiresAt)
    || Date.parse(command.artifactExpiresAt) <= Date.now() || !Number.isSafeInteger(command.byteLength) || command.byteLength <= 0
    || !/^[a-f0-9]{64}$/.test(command.sha256) || !/^[a-f0-9]{32}$/.test(command.md5)) {
    return failure('DATA_EXPORT_NOT_AVAILABLE', 'Izvoz trenutno nije dostupan. Učitajte trenutno stanje.');
  }
  const identity = sesijaSada(), accountId = identity.user?.id, revision = identity.accountRevision;
  if (!accountId) return failure('AUTH_REQUIRED', 'Prijavite se da preuzmete izvoz.');
  const current = () => sesijaSada().user?.id === accountId && sesijaSada().accountRevision === revision;
  if (signal?.aborted) return failure('DATA_EXPORT_INTERRUPTED', 'Preuzimanje je prekinuto.');
  const partCount = Math.ceil(command.byteLength / DATA_EXPORT_PART_BYTES);
  let nextIndex = 0, reading = false;
  const file: DataExportFile = { ...command, async readPart(index, writeSignal) {
    if (reading || index !== nextIndex || index >= partCount || !current() || signal?.aborted || writeSignal.aborted) throw new Error('EXPORT_DOWNLOAD_RETIRED');
    reading = true;
    const controller = new AbortController(), stop = () => controller.abort();
    const signals = [...new Set([signal, writeSignal].filter((value): value is AbortSignal => !!value))];
    for (const abortSignal of signals) abortSignal.addEventListener('abort', stop, { once: true });
    let timer: ReturnType<typeof setTimeout> | undefined, bytes: Uint8Array<ArrayBuffer> | undefined;
    let reader: ReadableStreamDefaultReader<Uint8Array> | undefined;
    const retired = () => !current() || controller.signal.aborted || Date.parse(command.artifactExpiresAt) <= Date.now();
    try {
      const work = async () => {
        const client = supabaseKlijent(), session = await client.auth.getSession();
        if (retired() || session.error || !sameId(session.data.session?.user.id, accountId) || !session.data.session?.access_token) throw new Error('EXPORT_DOWNLOAD_RETIRED');
        const urlValue = process.env.EXPO_PUBLIC_SUPABASE_URL, anon = process.env.EXPO_PUBLIC_SUPABASE_ANON_KEY;
        if (!urlValue || !anon) throw new Error('EXPORT_DOWNLOAD_UNAVAILABLE');
        const origin = new URL(urlValue);
        if (origin.username || origin.password || origin.search || origin.hash || !['', '/'].includes(origin.pathname)
          || (origin.protocol !== 'https:' && !(origin.protocol === 'http:' && ['127.0.0.1', 'localhost', '[::1]'].includes(origin.hostname)))) throw new Error('EXPORT_DOWNLOAD_UNAVAILABLE');
        const response = await exportFetch(`${origin.origin}/functions/v1/uskoci-data-export-download`, {
          method: 'POST', body: JSON.stringify({ receiptId: command.receiptId, artifactGeneration: command.artifactGeneration, partIndex: index }),
          signal: controller.signal, redirect: 'error',
          headers: { apikey: anon, Authorization: `Bearer ${session.data.session.access_token}`, 'Content-Type': 'application/json' },
        });
        if (retired()) { await response.body?.cancel(); throw new Error('EXPORT_DOWNLOAD_RETIRED'); }
        const expectedLength = Math.min(DATA_EXPORT_PART_BYTES, command.byteLength - index * DATA_EXPORT_PART_BYTES);
        const expiresAt = response.headers.get('x-uskoci-export-expires-at'), artifactExpiry = response.headers.get('x-uskoci-export-artifact-expires-at');
        const partSha = response.headers.get('x-uskoci-export-part-sha256');
        if (response.status !== 200 || response.headers.get('content-type')?.split(';')[0].trim() !== 'application/octet-stream'
          || !sameId(response.headers.get('x-uskoci-export-receipt'), command.receiptId)
          || !sameId(response.headers.get('x-uskoci-export-generation'), command.artifactGeneration)
          || response.headers.get('content-length') !== String(expectedLength)
          || response.headers.get('x-uskoci-export-byte-length') !== String(command.byteLength)
          || response.headers.get('x-uskoci-export-part-index') !== String(index)
          || response.headers.get('x-uskoci-export-part-count') !== String(partCount)
          || response.headers.get('x-uskoci-export-sha256') !== command.sha256 || response.headers.get('x-uskoci-export-md5') !== command.md5
          || !partSha || !/^[a-f0-9]{64}$/.test(partSha) || !timestamp(expiresAt) || Date.parse(expiresAt) <= Date.now()
          || Date.parse(expiresAt) > Date.parse(command.artifactExpiresAt) || !timestamp(artifactExpiry)
          || Date.parse(artifactExpiry) !== Date.parse(command.artifactExpiresAt) || !response.body) {
          await response.body?.cancel(); throw new Error('EXPORT_DOWNLOAD_INVALID');
        }
        bytes = new Uint8Array(expectedLength); reader = response.body.getReader(); let offset = 0;
        while (true) {
          const chunk = await reader.read();
          try {
            if (retired() || Date.now() >= Date.parse(expiresAt)) throw new Error('EXPORT_DOWNLOAD_RETIRED');
            if (chunk.done) break;
            if (offset + chunk.value.byteLength > expectedLength) throw new Error('EXPORT_DOWNLOAD_INVALID');
            bytes.set(chunk.value, offset); offset += chunk.value.byteLength;
          } finally { chunk.value?.fill(0); }
        }
        if (offset !== expectedLength || retired()) throw new Error('EXPORT_DOWNLOAD_INVALID');
        const actual = Array.from(new Uint8Array(await digest(CryptoDigestAlgorithm.SHA256, bytes)), byte => byte.toString(16).padStart(2, '0')).join('');
        if (actual !== partSha || retired() || Date.now() >= Date.parse(expiresAt)) throw new Error('EXPORT_DOWNLOAD_INVALID');
        return bytes;
      };
      const result = await Promise.race([work(), new Promise<never>((_, reject) => {
        timer = setTimeout(() => { controller.abort(); reject(new Error('EXPORT_DOWNLOAD_INTERRUPTED')); }, 60_000);
      })]);
      if (retired()) throw new Error('EXPORT_DOWNLOAD_RETIRED');
      nextIndex++; bytes = undefined;
      return result;
    } finally {
      bytes?.fill(0); if (timer) clearTimeout(timer); controller.abort();
      for (const abortSignal of signals) abortSignal.removeEventListener('abort', stop);
      if (reader) void reader.cancel().catch(() => undefined);
      reading = false;
    }
  } };
  if (!current()) return changed();
  return { ok: true, podatak: file };
}
