"""Build a rollback-only native LAB probe for signed final-service withdrawal.

The tracked AI-01 candidate remains SOURCE_ONLY. This generator strips that
fence only in a temporary SQL artifact whose last write is ROLLBACK. It does
not execute SQL or contact Supabase.
"""

from hashlib import sha256
from pathlib import Path
from tempfile import NamedTemporaryFile


ROOT = Path(__file__).resolve().parents[2]
CANDIDATE = ROOT / "scripts/sql/worker_last_service_signed_withdrawal_20261211.candidate.sql"
SOURCE_SHA256_LF = "5a388b82bc21aae80981e2624a9423eca6a76d1eebc087690648e1bffc9c2ccc"
FENCE = (
    "DO $source_only$ BEGIN\n"
    "  RAISE EXCEPTION 'AI01_LAST_SERVICE_SOURCE_ONLY_NATIVE_QUALIFICATION_REQUIRED';\n"
    "END $source_only$;\n"
)
LAB_REF = "fvyqqudqvizjrxaflhex"
ACCOUNT = "00000000-0000-4000-8000-00000000a101"
CONVERSATION = "00000000-0000-4000-8000-00000000a111"
CATEGORY = "a1300000-0000-4000-8000-000000000078"  # Tehničko crtanje, REMOTE in pinned LAB catalog
PREIMAGES = (
    ("private", "taxonomy_review_candidate_projection_v2", "8f796a510d9d7500ecc8a4c7437aff70"),
    ("public", "rpc_prepare_worker_ai_review_taxonomy", "439cfdc674f224a03f5046d242ffd7dd"),
    ("public", "rpc_prepare_worker_ai_review_taxonomy_confirmed", "279fd95aef91458a9987bc23714357c7"),
    ("private", "worker_provider_capacity_review_v1", "6c8ed5b5f4b03e9894da87549fade8f7"),
    ("private", "taxonomy_validate_capture_v2", "077c0f243640b2d16e720f6756204b00"),
    ("private", "taxonomy_commit_signed_capture_v2", "386c495b87fa9fefe8dd1fd2ef3b74b9"),
    ("private", "worker_bind_confirmed_review_v1", "55e15004f3923a56d85f798043f4dfbc"),
    ("private", "worker_provider_capacity_bind_review_v1", "fd388b7dc15bd510c70a63ac1394cf42"),
    ("public", "rpc_save_worker_ai_review", "c63cd74a399593745ba667b8477ebba4"),
)


def build() -> str:
    source = CANDIDATE.read_bytes().replace(b"\r\n", b"\n")
    if sha256(source).hexdigest() != SOURCE_SHA256_LF:
        raise RuntimeError("AI-01 source changed: review and repin this probe")
    candidate = source.decode("utf-8")
    if candidate.count(FENCE) != 1 or candidate.count("CREATE OR REPLACE FUNCTION") != 9:
        raise RuntimeError("AI-01 source fence or function count changed")
    candidate = candidate.replace(FENCE, "")
    expected = ",".join("('%s','%s','%s')" % row for row in PREIMAGES)
    return f"""-- Native LAB-only AI-01 functional proof. Execute as ONE SQL call; never split.
-- The whole synthetic Auth/review/Save operation is rolled back.
BEGIN;
SET LOCAL statement_timeout='60s';
SET LOCAL lock_timeout='3s';
DO $pre$ DECLARE v record; n integer; h text; BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker WHERE project_ref='{LAB_REF}'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')<>1
  OR EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
  OR EXISTS(SELECT 1 FROM cron.job WHERE active) OR EXISTS(SELECT 1 FROM net.http_request_queue)
 THEN RAISE EXCEPTION 'AI01_NATIVE_LAB_PREFLIGHT'; END IF;
 FOR v IN SELECT * FROM (VALUES {expected}) AS x(sch,nm,md5_expected) LOOP
  SELECT count(*),max(md5(p.prosrc)) INTO n,h FROM pg_proc p
   JOIN pg_namespace ns ON ns.oid=p.pronamespace
   WHERE ns.nspname=v.sch AND p.proname=v.nm;
  IF n<>1 OR h IS DISTINCT FROM v.md5_expected
   THEN RAISE EXCEPTION 'AI01_NATIVE_PREIMAGE_DRIFT %.%',v.sch,v.nm; END IF;
 END LOOP;
 IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
   JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
   WHERE c.id='{CATEGORY}' AND c.state='ESTABLISHED' AND m.execution_scope='REMOTE')
 THEN RAISE EXCEPTION 'AI01_NATIVE_CATEGORY_DRIFT'; END IF;
END $pre$;
{candidate}
INSERT INTO auth.users(id,email,created_at,raw_user_meta_data)
 VALUES('{ACCOUNT}','synthetic-ai01@lab.uskoci.invalid',now(),
 '{{"full_name":"AI01 sintetički korisnik"}}'::jsonb);
UPDATE public.app_profiles SET skills=ARRAY['Tehničko crtanje']::text[]
 WHERE account_id='{ACCOUNT}' AND kind='WORKER';
INSERT INTO private.work_taxonomy_worker_capabilities
 (worker_account_id,category_id,confirmed_at,allow_related_offers,excluded,origin)
 VALUES('{ACCOUNT}','{CATEGORY}',clock_timestamp(),true,false,'WORKER_CONFIRMED')
 ON CONFLICT (worker_account_id,category_id) DO NOTHING;
INSERT INTO private.taxonomy_confirmed_worker_modes_v1
 (worker_account_id,category_id,execution_scope,source_review_id,source_request_key,active)
 VALUES('{ACCOUNT}','{CATEGORY}','REMOTE',
 '00000000-0000-4000-8000-00000000a102','00000000-0000-4000-8000-00000000a103',true);
INSERT INTO private.worker_execution_mode_choices(worker_profile_id,worker_account_id,modes)
 SELECT id,account_id,ARRAY['REMOTE']::text[] FROM public.app_profiles
 WHERE account_id='{ACCOUNT}' AND kind='WORKER';
INSERT INTO public.ai_conversations(id,account_id,purpose,status)
 VALUES('{CONVERSATION}','{ACCOUNT}','PROFILE','OPEN');
INSERT INTO private.worker_ai_sessions
 (conversation_id,account_id,open_request_id,profile_id,base_hash,candidate,revision,safety)
 SELECT '{CONVERSATION}','{ACCOUNT}','00000000-0000-4000-8000-00000000a112',
 p.id,private.worker_ai_source_hash('{ACCOUNT}'::uuid),
 jsonb_set(private.worker_ai_initial('{ACCOUNT}'::uuid),'{{skills}}','[]'::jsonb),1,'ALLOW'
 FROM public.app_profiles p WHERE p.account_id='{ACCOUNT}' AND p.kind='WORKER';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
 '{{"sub":"{ACCOUNT}","role":"authenticated"}}',true);
DO $proof$ DECLARE r jsonb; saved jsonb; replay jsonb; BEGIN
 IF auth.uid() IS DISTINCT FROM '{ACCOUNT}'::uuid THEN RAISE EXCEPTION 'AI01_JWT_CONTEXT'; END IF;
 r:=public.rpc_prepare_worker_ai_review_taxonomy('{CONVERSATION}'::uuid,1,false);
 IF r->>'classificationState'<>'READY' OR r->>'canAccept'<>'true'
   OR r#>'{{profile,skills}}'<>'[]'::jsonb
 THEN RAISE EXCEPTION 'AI01_REVIEW_NOT_READY'; END IF;
 saved:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,
   r->>'displayedContentDigest','00000000-0000-4000-8000-00000000a113'::uuid);
 IF saved->>'saved'<>'true' THEN RAISE EXCEPTION 'AI01_SAVE_FAILED'; END IF;
 replay:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,
   r->>'displayedContentDigest','00000000-0000-4000-8000-00000000a113'::uuid);
 IF replay IS DISTINCT FROM saved THEN RAISE EXCEPTION 'AI01_IDEMPOTENCY_FAILED'; END IF;
END $proof$;
RESET ROLE;
DO $state$ BEGIN
 IF (SELECT skills FROM public.app_profiles WHERE account_id='{ACCOUNT}' AND kind='WORKER')
    <> ARRAY[]::text[]
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_worker_capabilities
    WHERE worker_account_id='{ACCOUNT}' AND excluded=false)
  OR EXISTS(SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1
    WHERE worker_account_id='{ACCOUNT}' AND active=true)
  OR EXISTS(SELECT 1 FROM private.worker_execution_mode_choices WHERE worker_account_id='{ACCOUNT}')
  OR (SELECT count(*) FROM private.worker_ai_saves WHERE account_id='{ACCOUNT}')<>1
  OR EXISTS(SELECT 1 FROM net.http_request_queue)
 THEN RAISE EXCEPTION 'AI01_WITHDRAWAL_STATE_FAILED'; END IF;
END $state$;
ROLLBACK;
SELECT (SELECT count(*) FROM auth.users) AS auth_after,
 (SELECT count(*) FROM private.worker_ai_saves) AS saves_after,
 (SELECT count(*) FROM net.http_request_queue) AS net_after,
 (SELECT count(*) FROM uskoci_lab.environment_marker WHERE project_ref='{LAB_REF}') AS marker_after;
"""


if __name__ == "__main__":
    with NamedTemporaryFile("w", encoding="utf-8", suffix=".sql", prefix="uskoci-ai01-lab-",
                            delete=False) as out:
        result = build()
        out.write(result)
        print(out.name)
        print(sha256(result.encode("utf-8")).hexdigest())
