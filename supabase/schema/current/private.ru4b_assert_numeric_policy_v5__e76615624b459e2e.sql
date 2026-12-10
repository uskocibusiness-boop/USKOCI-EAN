CREATE OR REPLACE FUNCTION private.ru4b_assert_numeric_policy_v5(p_actor_account_id uuid, p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare moment timestamptz;body text:=btrim(coalesce(p_text,''));
begin
 if p_actor_account_id is null or p_need_id is null or p_need_revision is null or p_need_revision<1 or p_subject_kind not in('QUESTION','ANSWER') or p_subject_kind is null
 or (p_subject_kind='QUESTION' and p_question_id is not null) or (p_subject_kind='ANSWER' and p_question_id is null) then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 if body='' then raise exception 'EMPTY_CONTENT' using errcode='P0001';end if;
 if p_subject_kind='ANSWER' then
  if char_length(body)>1000 then raise exception 'QA_ANSWER_TOO_LONG' using errcode='P0001';end if;
  return;
 end if;
 if char_length(body)>500 then raise exception 'QA_QUESTION_TOO_LONG' using errcode='P0001';end if;
 -- Final canonical ASK holds both locks until its accepted question and command
 -- commit. Pre-provider checks only admit this check; they reserve no quota.
 perform pg_advisory_xact_lock(hashtextextended('uskoci:qa-rate-v5:'||p_actor_account_id::text,9134));
 perform pg_advisory_xact_lock(hashtextextended('uskoci:qa-duplicate-v5:'||p_need_id::text||':'||p_need_revision::text,9135));
 moment:=clock_timestamp();
 if exists(select 1 from private.preselection_qa_questions x where x.need_id=p_need_id and x.need_revision=p_need_revision
  and private.ru4b_normalized_question_v5(x.question_text)=private.ru4b_normalized_question_v5(body)) then raise exception 'QA_DUPLICATE_QUESTION' using errcode='P0001';end if;
 if (select count(*) from private.preselection_qa_questions x where x.asker_account_id=p_actor_account_id and x.created_at>moment-interval '24 hours')>=10 then raise exception 'QA_ACCOUNT_DAILY_LIMIT' using errcode='P0001';end if;
 if (select count(*) from private.preselection_qa_questions x where x.asker_account_id=p_actor_account_id and x.need_id=p_need_id and x.created_at>moment-interval '24 hours')>=3 then raise exception 'QA_TASK_DAILY_LIMIT' using errcode='P0001';end if;
 if exists(select 1 from private.preselection_qa_questions x where x.asker_account_id=p_actor_account_id and x.created_at>moment-interval '60 seconds') then raise exception 'QA_ASK_COOLDOWN' using errcode='P0001';end if;
end $function$
