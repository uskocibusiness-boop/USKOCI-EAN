CREATE OR REPLACE FUNCTION private.resolve_media_snapshot_v5(owner_id uuid, paths jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ declare assets jsonb:='[]';value jsonb;p text;m private.owned_media_assets;resolved boolean:=true;begin
 if jsonb_typeof(paths) is distinct from 'array' then return jsonb_build_object('resolved',false,'assets',assets);end if;
 if jsonb_array_length(paths)>6 then return jsonb_build_object('resolved',false,'assets',assets);end if;
 for value in select x from jsonb_array_elements(paths) x loop
  if jsonb_typeof(value) is distinct from 'string' then resolved:=false;continue;end if;p:=value#>>'{}';
  select * into m from private.owned_media_assets where account_id=owner_id and storage_path=p and scope='TASK' and state='READY' and dispatch_outcome='STORED'
   and storage_path=account_id::text||'/v5/'||id::text||'/'||sanitized_sha256||'.jpg';
  if m.id is null or not exists(select 1 from storage.objects where bucket_id='profile-media' and name=p) then resolved:=false;continue;end if;
  assets:=assets||jsonb_build_array(jsonb_build_object('assetId',m.id,'path',m.storage_path,'sha256',m.sanitized_sha256,'width',m.width,'height',m.height,'byteSize',m.byte_size));
 end loop;
 if jsonb_array_length(paths)<>(select count(distinct x->>'assetId') from jsonb_array_elements(assets) x) then resolved:=false;end if;
 return jsonb_build_object('resolved',resolved,'assets',assets);
end $function$
