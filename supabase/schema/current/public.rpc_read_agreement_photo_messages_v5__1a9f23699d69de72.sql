CREATE OR REPLACE FUNCTION public.rpc_read_agreement_photo_messages_v5(p_expected_user_id uuid, p_agreement_id uuid, p_message_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=private.support_auth_v5(p_expected_user_id);items jsonb;begin
 perform private.agreement_photo_context_v5(u,p_agreement_id,null,false);
 if p_message_ids is null or cardinality(p_message_ids) not between 1 and 50 or array_ndims(p_message_ids)<>1 or array_lower(p_message_ids,1)<>1
 or array_position(p_message_ids,null) is not null or(select count(distinct x) from unnest(p_message_ids)x)<>cardinality(p_message_ids)
 then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 if(select count(*) from public.agreement_messages where agreement_id=p_agreement_id and id=any(p_message_ids))<>cardinality(p_message_ids)
 then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';end if;
 if exists(select 1 from public.agreement_messages m cross join lateral unnest(m.photo_asset_ids)x left join private.agreement_photo_uploads_v5 a on a.id=x
  where m.id=any(p_message_ids) and(a.id is null or a.attached_message_id is distinct from m.id or a.agreement_id<>m.agreement_id or a.agreement_version<>m.agreement_version or a.state<>'READY'))
 then raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode='55000';end if;
 select jsonb_agg(jsonb_build_object('messageId',m.id,'agreementVersion',m.agreement_version,'clientMessageId',m.client_message_id,'body',m.body,'assetIds',to_jsonb(m.photo_asset_ids),
 'photos',(select coalesce(jsonb_agg(jsonb_build_object('assetId',a.id,'width',a.width,'height',a.height,'byteSize',a.byte_size,'contentType','image/jpeg') order by ord),'[]')
 from unnest(m.photo_asset_ids) with ordinality x(id,ord) join private.agreement_photo_uploads_v5 a on a.id=x.id)) order by array_position(p_message_ids,m.id)) into items
 from public.agreement_messages m where m.id=any(p_message_ids);
 perform private.support_auth_v5(u);return jsonb_build_object('accountId',u,'agreementId',p_agreement_id,'messages',items,'authoritative',true);
end $function$
