import { bounded, BUCKET, bytesCount, CLAIM_BYTES, decodePart, expectedPath, hash, json, liveInstant, md5, objectAbsent, only, parseJSON, PART_BYTES, partLength, partPath, preflight, readBytes, Rejected, reserve, row, sha256, totalBytesCount, Transport, uuid } from '../_shared/data-export.ts';
import { runExportMaintenance } from './maintenance.mjs';
declare const Deno: { serve(handler: (req: Request) => Promise<Response> | Response): unknown };

type Claim = { kind: 'CLAIMED' | 'UPLOADED'; receiptId: string; accountId: string; artifactGeneration: string; attemptId: string;
  leaseExpiresAt: string; byteLength: number; sha256: string; md5: string; bucket: string; objectPath: string; artifactExpiresAt: string;
  partCount: number; partIndex: number | null; partByteLength: number | null; partSha256: string | null; partBase64: string | null };
function claimed(raw: unknown, receiptId: string | null, accountId: string | null, previous?: Claim): Claim {
  const value = row(raw);
  if (!value || !only(value, ['kind', 'receiptId', 'accountId', 'artifactGeneration', 'attemptId', 'leaseExpiresAt', 'byteLength', 'sha256', 'md5', 'bucket', 'objectPath', 'artifactExpiresAt', 'partCount', 'partIndex', 'partByteLength', 'partSha256', 'partBase64'])
    || !['CLAIMED', 'UPLOADED'].includes(String(value.kind)) || !uuid(value.receiptId) || !uuid(value.accountId)
    || !uuid(value.artifactGeneration) || !uuid(value.attemptId) || (receiptId !== null && value.receiptId !== receiptId)
    || (accountId !== null && value.accountId !== accountId) || !liveInstant(value.leaseExpiresAt) || !liveInstant(value.artifactExpiresAt)
    || !totalBytesCount(value.byteLength) || !hash(value.sha256) || !md5(value.md5) || value.bucket !== BUCKET
    || value.objectPath !== expectedPath(value.accountId, value.receiptId, value.artifactGeneration)
    || value.partCount !== Math.ceil(value.byteLength / PART_BYTES)) throw new Rejected(502, 'EXPORT_INVALID_RESPONSE');
  if (value.kind === 'CLAIMED' ? typeof value.partIndex !== 'number' || !Number.isInteger(value.partIndex) || value.partIndex < 0
    || value.partIndex >= Number(value.partCount) || !bytesCount(value.partByteLength) || value.partByteLength !== partLength(value.byteLength, value.partIndex)
    || !hash(value.partSha256) || typeof value.partBase64 !== 'string'
    : value.partIndex !== null || value.partByteLength !== null || value.partSha256 !== null || value.partBase64 !== null) {
    throw new Rejected(502, 'EXPORT_INVALID_RESPONSE');
  }
  if (previous && (['receiptId', 'accountId', 'artifactGeneration', 'attemptId', 'byteLength', 'sha256', 'md5', 'bucket', 'objectPath', 'artifactExpiresAt', 'partCount'] as const)
    .some(key => value[key] !== previous[key])) throw new Rejected(502, 'EXPORT_INVALID_RESPONSE');
  if (previous && value.kind === 'CLAIMED' && value.partIndex !== Number(previous.partIndex) + 1) throw new Rejected(502, 'EXPORT_INVALID_RESPONSE');
  return value as Claim;
}
async function verifyStored(transport: Transport, response: Response, claim: Claim) {
  const verified = await readBytes(response.body, PART_BYTES, transport.signal);
  try { if (verified.length !== claim.partByteLength || await sha256(verified) !== claim.partSha256) throw new Rejected(502, 'EXPORT_VERIFY_FAILED'); }
  finally { verified.fill(0); }
}
async function prepare(transport: Transport, receiptId: string | null, accountId: string | null) {
  const started = Date.now();
  const first = row(await transport.rpc('rpc_claim_data_export', { p_receipt_id: receiptId, p_account_id: accountId }, true, CLAIM_BYTES));
  if (first?.kind === 'NONE' && only(first, ['kind'])) return { kind: 'NOT_READY', code: 'NOT_AVAILABLE' };
  if (first?.kind === 'NOT_READY' && only(first, ['kind', 'code'])
    && ['EXPORT_POLICY_NOT_READY', 'EXPORT_POLICY_CHANGED', 'EXPORT_ACCOUNT_UNAVAILABLE'].includes(String(first.code))) {
    return { kind: 'NOT_READY', code: first.code === 'EXPORT_POLICY_NOT_READY' || first.code === 'EXPORT_POLICY_CHANGED' ? 'POLICY_NOT_READY' : 'NOT_AVAILABLE' };
  }
  let claim = claimed(first, receiptId, accountId), completing = false;
  try {
    while (claim.kind === 'CLAIMED') {
      const bytes = decodePart(claim.partBase64!); claim.partBase64 = null;
      try {
        if (bytes.length !== claim.partByteLength || await sha256(bytes) !== claim.partSha256) throw new Rejected(502, 'EXPORT_INVALID_RESPONSE');
        const path = transport.storagePath(partPath(claim.objectPath, claim.partIndex!));
        const existing = await transport.request(path, { method: 'GET' }, true);
        if (existing.ok) await verifyStored(transport, existing, claim);
        else {
          if (!await objectAbsent(existing, transport.signal)) throw new Rejected(503, 'EXPORT_STORAGE_UNAVAILABLE');
          // Unknown/409 upload resolves from this immutable path. Never upsert,
          // invent a new generation, or delete an uncertain committed part.
          try {
            const uploaded = await transport.request(path, { method: 'POST', headers: { 'Content-Type': 'application/octet-stream', 'x-upsert': 'false' }, body: bytes }, true);
            void uploaded.body?.cancel().catch(() => undefined);
          } catch { if (transport.signal.aborted) throw new Rejected(503, 'EXPORT_UNAVAILABLE'); }
          const stored = await transport.request(path, { method: 'GET' }, true);
          if (!stored.ok) { void stored.body?.cancel().catch(() => undefined); throw new Rejected(503, 'EXPORT_UPLOAD_FAILED'); }
          await verifyStored(transport, stored, claim);
        }
        if (!liveInstant(claim.leaseExpiresAt) || !liveInstant(claim.artifactExpiresAt)) throw new Rejected(409, 'EXPORT_ATTEMPT_STALE');
        const next = row(await transport.rpc('rpc_record_data_export_part', { p_receipt_id: claim.receiptId, p_attempt_id: claim.attemptId,
          p_part_index: claim.partIndex, p_byte_length: claim.partByteLength, p_sha256: claim.partSha256,
          p_continue: Date.now() - started < 35_000 }, true, CLAIM_BYTES));
        if (next?.kind === 'YIELDED' && only(next, ['kind', 'receiptId', 'artifactGeneration'])
          && next.receiptId === claim.receiptId && next.artifactGeneration === claim.artifactGeneration) return { kind: 'PROCESSING' };
        claim = claimed(next, claim.receiptId, claim.accountId, claim);
      } finally { bytes.fill(0); }
    }
    completing = true;
    const complete = row(await transport.rpc('rpc_complete_data_export', {
      p_receipt_id: claim.receiptId, p_attempt_id: claim.attemptId, p_byte_length: claim.byteLength, p_sha256: claim.sha256,
    }, true));
    if (!complete || !only(complete, ['receiptId', 'status', 'artifactGeneration', 'idempotentReplay'])
      || complete.receiptId !== claim.receiptId || complete.artifactGeneration !== claim.artifactGeneration || complete.status !== 'READY'
      || typeof complete.idempotentReplay !== 'boolean') throw new Rejected(502, 'EXPORT_INVALID_RESPONSE');
    return { kind: 'READY' };
  } catch (error) {
    // Completion may already be committed. Reclaim resumes the same frozen
    // generation and verified prefix; it never recomputes this person's copy.
    if (!completing && !transport.signal.aborted) {
      try { await transport.rpc('rpc_fail_data_export', { p_receipt_id: claim.receiptId, p_attempt_id: claim.attemptId,
        p_failure_code: error instanceof Rejected && ['EXPORT_STORAGE_UNAVAILABLE', 'EXPORT_UPLOAD_FAILED', 'EXPORT_VERIFY_FAILED'].includes(error.code) ? error.code : 'EXPORT_WORKER_FAILED', p_retryable: true }, true); }
      catch { /* A retired claim cannot fail a later worker; lease recovery owns an unknown outcome. */ }
    }
    return { kind: 'NOT_READY', code: 'RETRY_REQUIRED' };
  }
}
async function cleanup(transport: Transport, receiptId: string | null, accountId: string | null) {
  const claim = row(await transport.rpc('rpc_claim_data_export_cleanup', { p_receipt_id: receiptId, p_account_id: accountId }, true));
  if (claim?.kind === 'NONE' && only(claim, ['kind'])) return;
  if (!claim || !only(claim, ['kind', 'receiptId', 'accountId', 'artifactGeneration', 'cleanupAttemptId', 'leaseExpiresAt', 'bucket', 'objectPath', 'byteLength', 'partCount'])
    || claim.kind !== 'CLAIMED' || !uuid(claim.receiptId) || !uuid(claim.accountId) || !uuid(claim.artifactGeneration) || !uuid(claim.cleanupAttemptId)
    || (receiptId !== null && claim.receiptId !== receiptId) || (accountId !== null && claim.accountId !== accountId)
    || !liveInstant(claim.leaseExpiresAt) || claim.bucket !== BUCKET || !totalBytesCount(claim.byteLength)
    || claim.partCount !== Math.ceil(claim.byteLength / PART_BYTES)
    || claim.objectPath !== expectedPath(claim.accountId, claim.receiptId, claim.artifactGeneration)) throw new Rejected(502, 'EXPORT_INVALID_RESPONSE');
  let deleted = true;
  try {
    // Bounded metadata batches. Every expected path, including a late upload,
    // needs its own explicit absence before the generation is settled.
    for (let start = 0; start < Number(claim.partCount); start += 16) {
      const paths = Array.from({ length: Math.min(16, Number(claim.partCount) - start) }, (_, index) => partPath(String(claim.objectPath), start + index));
      const removed = await transport.request(`/storage/v1/object/${BUCKET}`, {
        method: 'DELETE', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ prefixes: paths }),
      }, true);
      if (!removed.ok) { void removed.body?.cancel().catch(() => undefined); throw new Rejected(503, 'EXPORT_UNAVAILABLE'); }
      void removed.body?.cancel().catch(() => undefined);
      let cursor = 0;
      const results = await Promise.allSettled(Array.from({ length: Math.min(4, paths.length) }, async () => {
        let absent = true;
        while (cursor < paths.length) {
          const path = paths[cursor++];
          const result = await transport.request(transport.storagePath(path), { method: 'GET' }, true);
          absent = await objectAbsent(result, transport.signal) && absent;
        }
        return absent;
      }));
      deleted = results.every(result => result.status === 'fulfilled' && result.value) && deleted;
    }
  } catch { deleted = false; }
  if (!liveInstant(claim.leaseExpiresAt)) throw new Rejected(409, 'EXPORT_ATTEMPT_STALE');
  const completed = row(await transport.rpc('rpc_complete_data_export_cleanup', { p_receipt_id: claim.receiptId,
    p_artifact_generation: claim.artifactGeneration, p_cleanup_attempt_id: claim.cleanupAttemptId, p_deleted: deleted }, true));
  if (!completed || !only(completed, ['receiptId', 'artifactGeneration', 'deleted']) || completed.receiptId !== claim.receiptId
    || completed.artifactGeneration !== claim.artifactGeneration || completed.deleted !== deleted) throw new Rejected(502, 'EXPORT_INVALID_RESPONSE');
}
Deno.serve(async req => {
  const early = preflight(req); if (early) return early;
  return bounded(req, async (transport, signal) => {
    const internal = transport.isInternal();
    const accountId = internal ? null : await transport.user();
    const release = reserve(accountId ?? 'internal-worker');
    try {
      const input = row(await parseJSON(req.body, 2048, signal));
      if (!input || !only(input, ['action', 'receiptId']) || !['prepare', 'cleanup', 'tick'].includes(String(input.action))
        || (input.action === 'tick' ? !internal || input.receiptId !== undefined : !uuid(input.receiptId))) return json({ code: 'EXPORT_REQUEST_INVALID' }, 400);
      const receiptId = input.action === 'tick' ? null : String(input.receiptId);
      if (!internal) {
        const status = row(await transport.rpc('rpc_get_data_export_status', {}));
        const request = row(status?.request);
        if (status?.hasRequest !== true || request?.receiptId !== receiptId) return json({ receiptId, kind: 'NOT_READY', code: 'NOT_AVAILABLE' });
      }
      if (input.action === 'cleanup') { await cleanup(transport, receiptId, accountId); return json({ receiptId, kind: 'NOT_READY', code: 'NOT_AVAILABLE' }); }
      if (internal && input.action === 'tick') {
        await runExportMaintenance(signal, () => prepare(transport, null, null), () => cleanup(transport, null, null));
        return json({ kind: 'TICK_COMPLETED' });
      }
      const result = await prepare(transport, receiptId, accountId);
      return json({ receiptId, ...result });
    } finally { release(); }
  });
});
