import { bounded, BUCKET, cors, expectedPath, hash, json, liveInstant, md5, only, parseJSON, PART_BYTES, partLength, partPath, preflight, readBytes, Rejected, reserve, row, sha256, totalBytesCount, uuid } from '../_shared/data-export.ts';
declare const Deno: { serve(handler: (req: Request) => Promise<Response> | Response): unknown };
Deno.serve(async req => {
  const early = preflight(req); if (early) return early;
  return bounded(req, async (transport, signal) => {
    const accountId = await transport.user(), release = reserve(accountId, true);
    let bytes: Uint8Array<ArrayBuffer> | undefined;
    try {
      const input = row(await parseJSON(req.body, 2048, signal));
      if (!input || !only(input, ['receiptId', 'artifactGeneration', 'partIndex']) || !uuid(input.receiptId) || !uuid(input.artifactGeneration)
        || typeof input.partIndex !== 'number' || !Number.isSafeInteger(input.partIndex) || input.partIndex < 0) return json({ code: 'EXPORT_REQUEST_INVALID' }, 400);
      const grant = row(await transport.rpc('rpc_authorize_data_export_download', { p_receipt_id: input.receiptId, p_artifact_generation: input.artifactGeneration }));
      if (!grant || !only(grant, ['receiptId', 'downloadGrantId', 'artifactGeneration', 'expiresAt'])
        || grant.receiptId !== input.receiptId || grant.artifactGeneration !== input.artifactGeneration
        || !uuid(grant.downloadGrantId) || !liveInstant(grant.expiresAt)) throw new Rejected(502, 'EXPORT_INVALID_RESPONSE');
      const args = { p_receipt_id: input.receiptId, p_download_grant_id: grant.downloadGrantId, p_account_id: accountId };
      const target = row(await transport.rpc('rpc_resolve_data_export_download', args, true));
      if (!target || !only(target, ['receiptId', 'accountId', 'downloadGrantId', 'artifactGeneration', 'expiresAt', 'artifactExpiresAt', 'bucket', 'objectPath', 'byteLength', 'sha256', 'md5', 'partSha256'])
        || target.receiptId !== input.receiptId || target.accountId !== accountId || target.downloadGrantId !== grant.downloadGrantId
        || target.artifactGeneration !== input.artifactGeneration || target.bucket !== BUCKET
        || target.objectPath !== expectedPath(accountId, input.receiptId, input.artifactGeneration)
        || !liveInstant(target.expiresAt) || !liveInstant(target.artifactExpiresAt) || Date.parse(target.expiresAt) > Date.parse(grant.expiresAt)
        || Date.parse(target.expiresAt) > Date.parse(target.artifactExpiresAt) || !totalBytesCount(target.byteLength) || !hash(target.sha256) || !md5(target.md5)
        || !Array.isArray(target.partSha256) || target.partSha256.length !== Math.ceil(target.byteLength / PART_BYTES)
        || !target.partSha256.every(hash)) throw new Rejected(502, 'EXPORT_INVALID_RESPONSE');
      if (input.partIndex >= target.partSha256.length) return json({ code: 'EXPORT_REQUEST_INVALID' }, 400);
      const partSha256 = target.partSha256[input.partIndex];
      const stored = await transport.request(transport.storagePath(partPath(String(target.objectPath), input.partIndex)), { method: 'GET' }, true);
      if (!stored.ok) { void stored.body?.cancel().catch(() => undefined); throw new Rejected(503, 'EXPORT_NOT_AVAILABLE'); }
      bytes = await readBytes(stored.body, PART_BYTES, signal);
      if (bytes.length !== partLength(target.byteLength, input.partIndex) || await sha256(bytes) !== partSha256) throw new Rejected(502, 'EXPORT_INVALID_RESPONSE');
      // Each bounded part is verified before release. All part hashes belong to
      // one immutable generation; an individual raw part is deliberately not JSON.
      const current = row(await transport.rpc('rpc_resolve_data_export_download', args, true));
      if (!current || Object.keys(target).some(key => JSON.stringify(current[key]) !== JSON.stringify(target[key]))
        || Object.keys(current).length !== Object.keys(target).length || !liveInstant(target.expiresAt) || signal.aborted) throw new Rejected(409, 'EXPORT_NOT_AVAILABLE');
      // Recheck this caller's live session and current grant after Storage, for
      // every part. Revocation/expiry prevents the next byte release.
      const live = await transport.rpc('rpc_confirm_data_export_download', { p_receipt_id: input.receiptId, p_download_grant_id: grant.downloadGrantId });
      if (live !== true || signal.aborted || !liveInstant(target.expiresAt) || !liveInstant(target.artifactExpiresAt)) throw new Rejected(409, 'EXPORT_NOT_AVAILABLE');
      const released = bytes; bytes = undefined;
      return new Response(released, { headers: { ...cors, 'Content-Type': 'application/octet-stream', 'Content-Length': String(released.length),
        'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff',
        'x-uskoci-export-receipt': input.receiptId, 'x-uskoci-export-generation': input.artifactGeneration,
        'x-uskoci-export-sha256': target.sha256, 'x-uskoci-export-md5': target.md5, 'x-uskoci-export-expires-at': target.expiresAt,
        'x-uskoci-export-artifact-expires-at': target.artifactExpiresAt, 'x-uskoci-export-byte-length': String(target.byteLength),
        'x-uskoci-export-part-index': String(input.partIndex), 'x-uskoci-export-part-count': String(target.partSha256.length),
        'x-uskoci-export-part-sha256': partSha256 } });
    } finally { bytes?.fill(0); release(); }
  });
});
