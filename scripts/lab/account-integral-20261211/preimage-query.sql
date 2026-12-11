-- Read-only LAB preimage for account/profile/preferences/cancellation composition.
-- Execute only against fvyqqudqvizjrxaflhex. No user rows or credentials are returned.
WITH targets(signature, purpose) AS (VALUES
  ('public.rpc_get_public_profile(uuid)', 'WI55_ACCOUNT_COMPLETED_COUNT'),
  ('private.notification_preferences_settings(public.notification_preferences)', 'WI62_PREFERENCES_SHAPE'),
  ('public.rpc_get_notification_preferences(uuid,text)', 'WI62_PREFERENCES_READ'),
  ('public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)', 'WI62_PREFERENCES_WRITE'),
  ('public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint)', 'UNCHANGED_PREFERENCES_PAIR_GUARD'),
  ('public.rpc_cancel_agreement(uuid,text)', 'O35_REASON_EXCEPTION'),
  ('public.rpc_cancel_agreement(uuid,text,integer)', 'UNCHANGED_CANCELLATION_VERSION_GUARD'),
  ('public.rpc_agreement_mutual_cancel_v1(uuid)', 'O35_REASON_PROJECTION'),
  ('public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)', 'O35_EXACT_REPLAY'),
  ('private.mutual_cancel_receipt_v1(private.agreement_mutual_cancellations_v1,uuid)', 'UNCHANGED_MUTUAL_RECEIPT_GUARD'),
  ('private.agreement_terms_current_v1(uuid,integer)', 'UNCHANGED_TERMS_GUARD')
)
SELECT jsonb_build_object(
  'projectRef', 'fvyqqudqvizjrxaflhex',
  'capturedAt', statement_timestamp(),
  'functions', jsonb_agg(jsonb_build_object(
    'signature', t.signature,
    'purpose', t.purpose,
    'exists', p.oid IS NOT NULL,
    'definition', CASE WHEN p.oid IS NOT NULL THEN pg_get_functiondef(p.oid) END,
    'definitionMd5', CASE WHEN p.oid IS NOT NULL THEN md5(pg_get_functiondef(p.oid)) END,
    'sourceMd5', md5(p.prosrc),
    'owner', pg_get_userbyid(p.proowner),
    'acl', p.proacl::text,
    'securityDefiner', p.prosecdef,
    'config', p.proconfig,
    'volatility', p.provolatile,
    'kind', p.prokind,
    'resultType', CASE WHEN p.oid IS NOT NULL THEN pg_get_function_result(p.oid) END
  ) ORDER BY t.signature)
) AS preimage
FROM targets t
LEFT JOIN pg_proc p ON p.oid = to_regprocedure(t.signature);
