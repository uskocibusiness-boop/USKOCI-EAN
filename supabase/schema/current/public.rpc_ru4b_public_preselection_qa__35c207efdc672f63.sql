CREATE OR REPLACE FUNCTION public.rpc_ru4b_public_preselection_qa(p_need_id uuid)
 RETURNS TABLE(question_id uuid, need_revision integer, question_text text, answer_version integer, answer_text text, edited boolean, answered_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select q.id,q.need_revision,q.question_text,a.answer_version,a.answer_text,(a.answer_version>1),q.answered_at
 from private.preselection_qa_questions q
 join public.needs n on n.id=q.need_id and n.revision=q.need_revision and n.status in('PUBLISHED','SELECTION')
 join lateral(select av.answer_version,av.answer_text from private.preselection_qa_answer_versions av
  where av.question_id=q.id order by av.answer_version desc limit 1) a on true
 where q.need_id=p_need_id and q.status='ANSWERED_PUBLIC' and auth.uid() is not null
 and not private.closure_account_restricted(auth.uid()) and not private.closure_account_restricted(n.requester_account_id)
 and not private.safety_pair_blocked(auth.uid(),n.requester_account_id)
 order by q.answered_at,q.id
 $function$
