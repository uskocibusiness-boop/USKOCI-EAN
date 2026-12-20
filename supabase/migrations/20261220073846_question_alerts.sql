alter function private.alert_target_allowed(uuid,text,jsonb) rename to alert_main_target;
create function private.alert_target_allowed(recipient uuid,kind text,data jsonb) returns boolean
language sql stable set search_path = '' as $$
  select case kind
    when 'QUESTION' then exists(select from private.task_questions q join private.jobs j on q.job_id=j.id
      where q.id=(data->>'questionId')::uuid and j.id=(data->>'taskId')::uuid
        and recipient in (q.author_id,j.owner_id) and private.question_visible(recipient,q,j))
    else private.alert_main_target(recipient,kind,data) end
$$;

create or replace function private.read_domain(actor uuid, op text, body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  case split_part(op,'.',1)
    when 'account' then return private.read_account(actor,op,body);
    when 'media' then return private.read_media(actor,op,body);
    when 'drafts' then return private.read_drafts(actor,op,body);
    when 'work' then return private.read_work(actor,op,body);
    when 'tasks' then return private.read_tasks(actor,op,body);
    when 'applications' then return private.read_applications(actor,op,body);
    when 'alerts' then return private.read_alerts(actor,op,body);
    when 'messages' then return private.read_messages(actor,op,body);
    when 'questions' then return private.read_questions(actor,op,body);
    else perform private.fail('UNKNOWN_OPERATION');
  end case;
end $$;

create or replace function private.write_domain(actor uuid, op text, body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
begin
  case split_part(op,'.',1)
    when 'account' then return private.write_account(actor,op,body);
    when 'media' then return private.write_media(actor,op,body);
    when 'drafts' then return private.write_drafts(actor,op,body);
    when 'work' then return private.write_work(actor,op,body);
    when 'tasks' then return private.write_tasks(actor,op,body);
    when 'applications' then return private.write_applications(actor,op,body);
    when 'alerts' then return private.write_alerts(actor,op,body);
    when 'messages' then return private.write_messages(actor,op,body);
    else perform private.fail('UNKNOWN_OPERATION');
  end case;
end $$;

notify pgrst,'reload schema';
