do $$
declare owner_id uuid:=pg_temp.person('Majstor'); guest uuid:=pg_temp.person('Milan');
  allowed_id uuid:=pg_temp.task(owner_id); other_id uuid:=pg_temp.task(owner_id); result jsonb;
begin
  result:=private.read_domain(guest,'tasks.search',jsonb_build_object('ids',array[allowed_id,gen_random_uuid()]));
  perform pg_temp.expect(result->>'total'='1' and result#>>'{pins,0,id}'=allowed_id::text and result#>>'{items,0,id}'=allowed_id::text, 'pin membership');
  perform private.write_domain(owner_id,'account.block',jsonb_build_object('userId',guest));
  result:=private.read_domain(guest,'tasks.search',jsonb_build_object('ids',array[allowed_id,other_id]));
  perform pg_temp.expect(result->>'total'='0' and result->'pins'='[]','block overrules id search');
end $$;
