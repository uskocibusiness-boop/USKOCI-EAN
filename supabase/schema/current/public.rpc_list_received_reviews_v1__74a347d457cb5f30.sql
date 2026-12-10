CREATE OR REPLACE FUNCTION public.rpc_list_received_reviews_v1(p_limit integer DEFAULT 20, p_after text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_limit integer;
  v_after_at timestamptz;
  v_after_id uuid;
  v_mode text;
  v_page jsonb;
  v_items jsonb;
  v_more boolean;
  v_total bigint;
  v_listed bigint;
begin
  -- PROFILE-TRUST (2026-10-07): the CALLER's received reviews, newest first, keyset paged (createdAt, reviewId), at most 50 a page.
  -- Every item is the caller's own Dogovor (agreementId, taskTitle). Which reviews are listed one by one is the owner's open
  -- decision (private.received_reviews_detail_v1(), default COMMENTED_ONLY: the accepted D12 default keeps star-only reviews
  -- aggregate-only); totalCount and notListedCount make the list add up to the public reviewCount.
  -- The comment follows the D12 reader rules (public.rpc_list_review_comments_v1) for the reviewed person as viewer, with the owner's
  -- decision A09 (2026-10-02): a hidden (moderated) comment, an author under a closure restriction, an author in another world and an
  -- author whose profile is not ACTIVE show no comment and no face; a comment whose AUTHOR blocked the caller IS shown with the
  -- author's face masked (agreementId stays, so it can be reported); a comment by someone the CALLER blocked is not shown and the
  -- face is masked. Only bilaterally published reviews enter this list or its totals.
  -- Comment moderation/visibility never edits the immutable published stars.
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode = '42501'; end if;
  if private.closure_account_restricted(v_actor) then raise exception 'ACCOUNT_CLOSING' using errcode = '42501'; end if;
  v_limit := least(greatest(coalesce(p_limit, 20), 1), 50);
  if p_after is not null then
    if p_after !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}[.][0-9]{6}Z[|][0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      raise exception 'INVALID_PAGE' using errcode = '22023';
    end if;
    begin
      v_after_at := split_part(p_after, '|', 1)::timestamptz;
      v_after_id := split_part(p_after, '|', 2)::uuid;
    exception when data_exception then
      raise exception 'INVALID_PAGE' using errcode = '22023';
    end;
  end if;
  v_mode := private.received_reviews_detail_v1();
  with base as (
    select rv.id, rv.created_at, rv.rating, rv.tags, rv.agreement_id,
      rv.reviewer_account_id = ag.requester_account_id as by_requester,
      n.title,
      ap.id as author_profile_id, ap.display_name as author_name, ap.avatar_path as author_avatar,
      coalesce(ap.profile_status = 'ACTIVE' and ap.kind in ('REQUESTER', 'WORKER'), false) as author_active,
      cm.review_id is not null as has_comment, cm.comment, cm.hidden_at,
      exists(select 1 from private.account_blocks b where b.active
              and b.blocker_account_id = rv.reviewer_account_id and b.blocked_account_id = v_actor) as author_blocked_me,
      exists(select 1 from private.account_blocks b where b.active
              and b.blocker_account_id = v_actor and b.blocked_account_id = rv.reviewer_account_id) as i_blocked_author,
      private.closure_account_restricted(rv.reviewer_account_id) as author_restricted,
      private.accounts_same_world(v_actor, rv.reviewer_account_id) as same_world
    from private.agreement_reviews rv
    join public.agreements ag on ag.id = rv.agreement_id
    join public.needs n on n.id = ag.need_id
    left join public.app_profiles ap
      on ap.id = case when rv.reviewer_account_id = ag.requester_account_id then ag.requester_profile_id else ag.worker_profile_id end
     and ap.account_id = rv.reviewer_account_id
    left join private.agreement_review_comments_v1 cm
      on cm.review_id = rv.id and cm.author_account_id = rv.reviewer_account_id and cm.target_account_id = rv.target_account_id
    where rv.target_account_id = v_actor
      and private.agreement_review_published_v1(rv.id)
  ), decided as (
    select b.*,
      (b.author_active and not b.author_restricted and b.same_world and not b.author_blocked_me and not b.i_blocked_author) as face_visible,
      (b.has_comment and b.hidden_at is null and b.author_active and not b.author_restricted and b.same_world
        and not b.i_blocked_author) as comment_visible
    from base b
  ), listed as (
    select d.* from decided d where v_mode = 'ALL' or d.comment_visible
  ), page as (
    select l.* from listed l
     where v_after_at is null or (l.created_at, l.id) < (v_after_at, v_after_id)
     order by l.created_at desc, l.id desc
     limit v_limit + 1
  )
  select
    (select coalesce(jsonb_agg(jsonb_build_object(
        'reviewId', p.id,
        'rating', p.rating,
        'tags', to_jsonb(p.tags),
        'createdAt', p.created_at,
        'agreementId', p.agreement_id,
        'taskTitle', p.title,
        'receivedAs', case when p.by_requester then 'WORKER' else 'REQUESTER' end,
        'reviewer', case when p.face_visible
          then jsonb_build_object('profileId', p.author_profile_id, 'role', case when p.by_requester then 'REQUESTER' else 'WORKER' end,
                                  'displayName', nullif(btrim(p.author_name), ''), 'avatarPath', p.author_avatar, 'masked', false)
          else jsonb_build_object('profileId', null, 'role', case when p.by_requester then 'REQUESTER' else 'WORKER' end,
                                  'displayName', null, 'avatarPath', null, 'masked', true) end,
        'comment', case when p.comment_visible then p.comment end,
        'cursor', to_char(p.created_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') || '|' || p.id::text)
        order by p.created_at desc, p.id desc), '[]'::jsonb) from page p),
    (select count(*) from decided),
    (select count(*) from listed)
  into v_page, v_total, v_listed;
  v_more := jsonb_array_length(v_page) > v_limit;
  if v_more then v_page := v_page - v_limit; end if;
  select coalesce(jsonb_agg(e.item - 'cursor' order by e.ord), '[]'::jsonb) into v_items
    from jsonb_array_elements(v_page) with ordinality e(item, ord);
  return jsonb_build_object(
    'schema', 'RECEIVED_REVIEWS_V1',
    'mode', v_mode,
    'items', v_items,
    'hasMore', v_more,
    'nextAfter', case when v_more then v_page->(v_limit - 1)->>'cursor' end,
    'limit', v_limit,
    'totalCount', v_total,
    'notListedCount', v_total - v_listed,
    'asOf', statement_timestamp(),
    'authoritative', true);
end;
$function$
