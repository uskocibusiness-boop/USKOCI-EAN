\set k random(1, :workers)
begin;
select set_config('request.jwt.claims', json_build_object('sub', (select uid from lab_load.workers where k = :k), 'role', 'authenticated')::text, true);
set local role authenticated;
select public.rpc_discovery_v1('{"mode":"PAGE","filter":{"text":"","price":"all","where":"any","places":1,"when":"any","dates":null,"place":null,"forMe":true},"anchor":null,"scope":{"kind":"ALL"},"limit":50,"after":null}'::jsonb) is not null;
end;
