-- LAB 17.12.2026 (owner: "Da" to simplifying the account-closure guard).
-- Before: readiness for retention and account-closure erasure also required that a digest of ~311 function bodies plus the
-- schema equal a literal written into private.retention_ai_source_ready(). Every SQL change turned the guard off until a manual
-- "rebind", and each check recomputed the digest (~0.1 s), several times per Cron tick.
-- Now: the structural checks stay exactly as they were (AI tables, columns, foreign keys, triggers and their bodies, the three
-- closure helpers, policy rules, privacy document); only the live whole-code digest comparison is removed. The stored digests
-- stay as an audit record of the reviewed source. Code changes are reviewed through the repository and migrations instead.
-- After this, the rebind step in older scripts is no longer needed (and must not be run: it looks for the removed literal).
begin;
do $simplify$
declare def text; n int;
begin
  -- 1. Readiness: drop the digest literal clause.
  def := pg_get_functiondef('private.retention_ai_source_ready()'::regprocedure);
  n := (select count(*) from regexp_matches(def, '\s+and private\.closure_source_digest_v5\(\)=''[0-9a-f]{64}''', 'g'));
  if n <> 1 then raise exception 'READY_DIGEST_CLAUSE_NOT_FOUND %', n; end if;
  execute regexp_replace(def, '\s+and private\.closure_source_digest_v5\(\)=''[0-9a-f]{64}''', '');
  -- 2. Erasure binding: the stored digest must exist; it no longer has to equal a live recomputation.
  def := pg_get_functiondef('private.closure_erasure_binding_v5()'::regprocedure);
  if position('s is distinct from private.closure_source_digest_v5() or ' in def) = 0 then raise exception 'ERASURE_DIGEST_CLAUSE_NOT_FOUND'; end if;
  execute replace(def, 's is distinct from private.closure_source_digest_v5() or ', '');
  -- 3. Closure binding: the policy's source digest must equal the stored one (unchanged); the live recomputation is dropped.
  def := pg_get_functiondef('private.closure_binding_v5()'::regprocedure);
  if position(E' or m->>''sourceSha256'' is distinct from private.closure_source_digest_v5()\n' in def) = 0 then raise exception 'CLOSURE_DIGEST_CLAUSE_NOT_FOUND'; end if;
  execute replace(def, E' or m->>''sourceSha256'' is distinct from private.closure_source_digest_v5()\n', E'\n');
end $simplify$;
commit;
