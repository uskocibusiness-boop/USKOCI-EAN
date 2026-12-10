CREATE OR REPLACE FUNCTION public.rpc_ru4b_owner_preselection_questions(p_need_id uuid)
 RETURNS TABLE(question_id uuid, need_revision integer, question_text text, status text, created_at timestamp with time zone, answer_version integer, answer_text text, edited boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select q.id,q.need_revision,q.question_text,q.status,q.created_at,
         a.answer_version,a.answer_text,coalesce(a.answer_version>1,false)
  from private.preselection_qa_questions q
  join public.needs n on n.id=q.need_id
  left join lateral (
    select av.answer_version,av.answer_text from private.preselection_qa_answer_versions av
    where av.question_id=q.id order by av.answer_version desc limit 1
  ) a on true
  where q.need_id=p_need_id and n.requester_account_id=auth.uid()
  order by q.created_at desc,q.id desc
$function$
