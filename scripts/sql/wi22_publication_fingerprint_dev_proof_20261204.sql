-- WI-22 DEV proof (rolled back: ends in RAISE EXCEPTION). A real DRAFT task, only its price basis changed (same amount,
-- same revision): the publication fingerprint and the edit base marker both change, so an earlier decision is stale.
-- Result: need=9d64ead5 status=DRAFT amount=3000 basis TOTAL->HOURLY revision=1 fingerprint_changed=t edit_marker_changed=t
-- Apply readback: post md5 f9c12b4a8b28b1dcb2cee03d44ac373b, ACL {postgres=X/postgres}; the 27 tasks without a basis keep the
-- exact fingerprint (md5 of all 7ed6ccd3...) and edit marker (de0fdd35...); all 38 with a basis changed; closure_source_digest_v5 unchanged.
do $proof$
declare n public.needs; f1 text; f2 text; m1 text; m2 text; out text;
begin
  select * into n from public.needs where status='DRAFT' and price_basis='TOTAL' order by id limit 1;
  f1 := private.need_publication_fingerprint_snapshot(n.id)->>'canonicalFingerprint'; m1 := private.need_edit_base_marker(n.id);
  set local session_replication_role = replica;
  update public.needs set price_basis='HOURLY' where id=n.id;   -- only the basis; same amount, same revision
  f2 := private.need_publication_fingerprint_snapshot(n.id)->>'canonicalFingerprint'; m2 := private.need_edit_base_marker(n.id);
  out := format('need=%s status=%s amount=%s basis TOTAL->HOURLY revision=%s fingerprint_changed=%s edit_marker_changed=%s',
    left(n.id::text,8), n.status, n.requester_price_rsd, n.revision, f1<>f2, m1<>m2);
  raise exception 'WI22_PROOF_ROLLED_BACK %', out;
end
$proof$;
