-- LAB: povlačenje 18 SQL funkcija bez ijednog pozivaoca (graf poziva 16.12.2026: kod aplikacije i Edge, okidači, Cron, RLS, prikazi, podrazumevane vrednosti, međusobni pozivi).
-- Isključene su funkcije koje pominju testovi ili pomoćne skripte i one za budžet, zadržavanje podataka, zatvaranje naloga, moderaciju i bezbednost.
-- Preimage: md5(pg_get_functiondef). Bez CASCADE: postojeća zavisnost prekida paket.
begin;
do $g$ declare bad text; begin
  select string_agg(x.sig, ', ') into bad from (values
    ('private.agreement_location_receipt(private.agreement_location_commands)', '3dba445faa3921a2c7c2732d3bb65e1f'),
    ('private.jsonb_text_array(jsonb)', '31402b36034f8a21038cd927454b4b72'),
    ('public.rpc_ai_apply_interview_turn_service(uuid,uuid,text,text,text,jsonb)', '275338ee1e672b179bdc68711215e866'),
    ('public.rpc_ai_correct_fact(uuid,text)', '7fe3361492eeff007636cf19f4da3e09'),
    ('public.rpc_ai_open_conversation(text)', '067f372eb7889d3db7ad4947821c62a3'),
    ('public.rpc_ai_propose_fact(uuid,text,jsonb,text,text,numeric,text)', '829b9045383152eef49d766fbbb1a49e'),
    ('public.rpc_ai_publish_need(uuid,uuid)', '9bf4022e99307c766f39902b95c1c5f5'),
    ('public.rpc_confirm_need_edit(uuid,integer,text,jsonb)', '63cfad5358910c80ce5674fabf57cb8e'),
    ('public.rpc_list_my_agreements()', '90c8d549222cd733bb80480c139266eb'),
    ('public.rpc_propose_agreement_change(uuid,integer,jsonb,text,text)', '230d85239a908443b3d713094f7fd6eb'),
    ('public.rpc_read_agreement_current_location(uuid,uuid)', '310cecd30df678243099bb34b4ac3b01'),
    ('public.rpc_read_agreement_location_command(uuid,uuid,uuid)', 'eeefa09c40c0469dd8d9d79aab545561'),
    ('public.rpc_taxonomy_assign_worker_skills_service(uuid,text[])', 'a9a02cd0af932477fd86df3dc1a46cb8'),
    ('public.rpc_taxonomy_ensure_path_service(text[],text,text[])', '92a9a9e367836ce77bf4c9f9668fe16f'),
    ('public.rpc_write_agreement_current_location(uuid,uuid,integer,uuid,text,text,jsonb,boolean)', '8d07617f637fd8575329fdd0eea903d3'),
    ('private.taxonomy_browse_children_v1(text,uuid,integer,integer)', '2160e1f2e53aa0cdab117e431ed2795a'),
    ('private.viewer_same_world(uuid)', '9c9b3c04b20067906ecb632672d19462'),
    ('private.worker_area_city_key_v1(text)', '6ea6e5923e7aaf8934ac277a864b9067')
  ) as x(sig, h)
  where to_regprocedure(x.sig) is null or md5(pg_get_functiondef(to_regprocedure(x.sig))) <> x.h;
  if bad is not null then raise exception 'Preimage se ne poklapa: %', bad; end if;
end $g$;
drop function private.agreement_location_receipt(private.agreement_location_commands);
drop function private.jsonb_text_array(jsonb);
drop function public.rpc_ai_apply_interview_turn_service(uuid,uuid,text,text,text,jsonb);
drop function public.rpc_ai_correct_fact(uuid,text);
drop function public.rpc_ai_open_conversation(text);
drop function public.rpc_ai_propose_fact(uuid,text,jsonb,text,text,numeric,text);
drop function public.rpc_ai_publish_need(uuid,uuid);
drop function public.rpc_confirm_need_edit(uuid,integer,text,jsonb);
drop function public.rpc_list_my_agreements();
drop function public.rpc_propose_agreement_change(uuid,integer,jsonb,text,text);
drop function public.rpc_read_agreement_current_location(uuid,uuid);
drop function public.rpc_read_agreement_location_command(uuid,uuid,uuid);
drop function public.rpc_taxonomy_assign_worker_skills_service(uuid,text[]);
drop function public.rpc_taxonomy_ensure_path_service(text[],text,text[]);
drop function public.rpc_write_agreement_current_location(uuid,uuid,integer,uuid,text,text,jsonb,boolean);
drop function private.taxonomy_browse_children_v1(text,uuid,integer,integer);
drop function private.viewer_same_world(uuid);
drop function private.worker_area_city_key_v1(text);
commit;
