-- WI-21 DEV proof (rolled back: ends in RAISE EXCEPTION, nothing is kept). A real CONFIRMED Dogovor at terms version 2:
-- the worker who last saw version 1 is refused; the current version runs the unchanged writer; the unversioned old shape
-- still works; a stranger gets the writer's own NOT_PARTY; confirm/cancel replay after settling.
-- Result (rolled back): stale_mark=STALE_REVIEW_REQUIRED/current=2 after_stale=CONFIRMED current_mark=AWAITING_REQUESTER mark_replay_same=true stranger=NOT_PARTY stale_confirm=STALE_REVIEW_REQUIRED old_confirm=COMPLETED/replay=false settled_replay=true; readback after: CONFIRMED/CONFIRMED, not marked.
do $proof$
declare
  ag constant uuid := '2a689c81-36fd-4174-9335-f87bc2ffb566';
  a public.agreements%rowtype;
  out text := '';
  r jsonb;
  t timestamptz;
  st text;
begin
  select * into a from public.agreements where id = ag;
  perform set_config('request.jwt.claims', json_build_object('sub', a.worker_account_id, 'role', 'authenticated')::text, true);
  begin perform public.rpc_mark_work_done(ag, a.current_version - 1); out := out || 'stale_mark=ACCEPTED ';
  exception when others then get stacked diagnostics st = pg_exception_detail; out := out || 'stale_mark=' || sqlerrm || '/current=' || st || ' '; end;
  select state into st from public.agreement_execution where agreement_id = ag; out := out || 'after_stale=' || st || ' ';
  t := public.rpc_mark_work_done(ag, a.current_version);
  select state into st from public.agreement_execution where agreement_id = ag; out := out || 'current_mark=' || st || ' ';
  out := out || 'mark_replay_same=' || (public.rpc_mark_work_done(ag, a.current_version) = t) || ' ';
  perform set_config('request.jwt.claims', json_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
  begin perform public.rpc_report_problem(ag, 'x', 1); out := out || 'stranger=ACCEPTED ';
  exception when others then out := out || 'stranger=' || sqlerrm || ' '; end;
  perform set_config('request.jwt.claims', json_build_object('sub', a.requester_account_id, 'role', 'authenticated')::text, true);
  begin perform public.rpc_confirm_completion(ag, a.current_version - 1); out := out || 'stale_confirm=ACCEPTED ';
  exception when others then out := out || 'stale_confirm=' || sqlerrm || ' '; end;
  r := public.rpc_confirm_completion(ag);   -- the installed APK's unversioned shape
  out := out || 'old_confirm=' || (r->>'state') || '/replay=' || (r->>'idempotentReplay') || ' ';
  r := public.rpc_confirm_completion(ag, a.current_version - 1);
  out := out || 'settled_replay=' || (r->>'idempotentReplay') || ' ';
  raise exception 'WI21_PROOF_ROLLED_BACK %', out;
end
$proof$;
