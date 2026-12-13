-- Ove isključivo sintetičke redove uklanja završni owned-stack cleanup.
__FIXTURE_SQL__
DO $setup$ DECLARE a uuid:='00000000-0000-4000-8000-00000000d101';b uuid:='00000000-0000-4000-8000-00000000d102';j jsonb;
BEGIN
 IF private.retention_ai_source_ready() IS DISTINCT FROM false THEN RAISE EXCEPTION 'O10_NATIVE_RACE_ORIGINALNI_GATE_PROMENJEN';END IF;
 PERFORM pg_temp.o10_task('00000000-0000-4000-8000-00000000d150',31,true);
 INSERT INTO private.retention_scan_cursors(scope_id) VALUES(a);
 -- Interni claim helper je postgres-only. Ovaj pripremni ulaz ne zaobilazi
 -- javni readiness: oba stvarna execute pokušaja idu kroz javni service RPC.
 j:=private.claim_retention_task(a,private.retention_execution_binding());
 IF j->>'kind'<>'CLAIMED' THEN RAISE EXCEPTION 'O10_NATIVE_RACE_PRIPREMA_NEUSPELA';END IF;
 INSERT INTO private.retention_holds(account_id,hold_key,active,revision) VALUES(b,'o10_native_race_recipient_hold',true,1);
END $setup$;
SELECT jsonb_build_object('status','O10_NATIVE_RACE_PRIPREMLJEN','readiness',private.retention_ai_source_ready(),
 'candidate',private.retention_task_candidate('00000000-0000-4000-8000-00000000d150')->>'code');
