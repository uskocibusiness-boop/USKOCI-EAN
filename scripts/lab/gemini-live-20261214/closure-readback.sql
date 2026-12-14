-- Read-only cleanup proof for the two explicitly synthetic Gemini subjects.
-- No passwords, token contents, identity payloads or unrelated accounts.
WITH subjects(id) AS (VALUES
  ('00000000-0000-4000-8000-00000000fa61'::uuid),
  ('00000000-0000-4000-8000-00000000fa62'::uuid)
), executions AS (
  SELECT e.* FROM private.closure_executions_v5 e JOIN subjects s ON s.id=e.account_id
)
SELECT jsonb_build_object(
  'observedAt',clock_timestamp(),'projectRef',(SELECT project_ref FROM uskoci_lab.environment_marker),
  'sourceReady',private.retention_ai_source_ready(),'sourceDigest',private.closure_source_digest_v5(),
  'executions',(SELECT jsonb_agg(jsonb_build_object('accountId',account_id,'generation',generation,
    'state',state,'requestedAt',requested_at,'lastCheckedAt',last_checked_at,'closedAt',closed_at) ORDER BY account_id) FROM executions),
  'actions',(SELECT jsonb_agg(jsonb_build_object('accountId',a.account_id,'kind',a.kind,'state',a.state,
    'dispatchedAt',a.dispatched_at,'verifiedAt',a.verified_at) ORDER BY a.account_id,a.kind)
    FROM private.closure_actions_v5 a JOIN subjects s ON s.id=a.account_id),
  'redactionSteps',(SELECT jsonb_agg(to_jsonb(x) ORDER BY x.account_id) FROM
    (SELECT r.account_id,r.generation,count(*)::integer total,count(*) FILTER(WHERE r.state='VERIFIED')::integer verified,
      min(r.verified_at) first_verified_at,max(r.verified_at) last_verified_at
     FROM private.closure_redaction_steps_v5 r JOIN subjects s ON s.id=r.account_id GROUP BY r.account_id,r.generation)x),
  'subjects',(SELECT jsonb_agg(jsonb_build_object('id',s.id,'authRowExists',u.id IS NOT NULL,
    'deletedAt',u.deleted_at,'passwordEmpty',coalesce(u.encrypted_password,'')='',
    'metadataEmpty',coalesce(u.raw_user_meta_data,'{}'::jsonb)='{}'::jsonb AND coalesce(u.raw_app_meta_data,'{}'::jsonb)='{}'::jsonb,
    'sessions',(SELECT count(*) FROM auth.sessions a WHERE a.user_id=s.id),
    'identityRows',(SELECT count(*) FROM auth.identities i WHERE i.user_id=s.id),
    'identityPayloadErased',NOT EXISTS(SELECT 1 FROM auth.identities i WHERE i.user_id=s.id AND coalesce(i.identity_data,'{}'::jsonb)<>'{}'::jsonb)
  ) ORDER BY s.id) FROM subjects s LEFT JOIN auth.users u ON u.id=s.id),
  'retainedAiMetadataRows',jsonb_build_object('conversations',(SELECT count(*) FROM public.ai_conversations a JOIN subjects s ON s.id=a.account_id),'needTurns',(SELECT count(*) FROM private.ai_need_turn_commands a JOIN subjects s ON s.id=a.account_id),'workerSessions',(SELECT count(*) FROM private.worker_ai_sessions a JOIN subjects s ON s.id=a.account_id),'workerTurns',(SELECT count(*) FROM private.worker_ai_turns a JOIN subjects s ON s.id=a.account_id)),
  'aiPayloadRedaction',jsonb_build_object(
    'messageRows',(SELECT count(*) FROM public.ai_messages a JOIN subjects s ON s.id=a.account_id),
    'workerCandidatesErased',NOT EXISTS(SELECT 1 FROM private.worker_ai_sessions a JOIN subjects s ON s.id=a.account_id WHERE a.candidate IS DISTINCT FROM '{"erasedBy":"AF-D22"}'::jsonb OR a.provider_capacity_draft IS DISTINCT FROM '[]'::jsonb),
    'needPreparedInputsErased',NOT EXISTS(SELECT 1 FROM private.ai_need_turn_commands a JOIN subjects s ON s.id=a.account_id WHERE a.prepared_input IS NOT NULL),
    'workerPreparedInputsErased',NOT EXISTS(SELECT 1 FROM private.worker_ai_turns a JOIN subjects s ON s.id=a.account_id WHERE a.prepared_input IS NOT NULL)),
  'cronRuns',(SELECT jsonb_agg(jsonb_build_object('runId',d.runid,'jobName',j.jobname,'status',d.status,
    'startedAt',d.start_time,'endedAt',d.end_time) ORDER BY d.start_time)
    FROM cron.job_run_details d JOIN cron.job j ON j.jobid=d.jobid
    WHERE j.jobname='uskoci_edge_workers' AND d.start_time>=(SELECT min(requested_at) FROM executions)
      AND d.start_time<=coalesce((SELECT max(closed_at) FROM executions),clock_timestamp())+interval '1 minute')
) AS evidence;
