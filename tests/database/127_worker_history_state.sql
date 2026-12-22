do $history$
declare
  owner_id uuid:=pg_temp.person('Mia','RS',true);
  other_id uuid:=pg_temp.person('Pera','RS',true);
  original uuid:=(private.write_domain(owner_id,'work.edit','{"version":1}')->>'id')::uuid;
  accepted uuid:=(private.write_domain(owner_id,'work.edit','{"version":1}')->>'id')::uuid;
  task_id uuid:=gen_random_uuid();
  preview jsonb:=private.read_drafts(owner_id,'drafts.get',jsonb_build_object('id',original));
  task_view jsonb;
  fresh uuid;
  row_data jsonb;
begin
  insert into private.drafts(id,owner_id,kind,market,stage)
    values(task_id,owner_id,'NEED','RS','EMPTY');
  task_view:=private.draft_view(owner_id,task_id);
  perform pg_temp.expect(not (preview?'profileChanged') and not (task_view?'profileChanged')
    and preview->>'baseProfileVersion'='1','The initial worker draft and the unrelated request can be edited');
  perform private.write_domain(owner_id,'work.accept',jsonb_build_object('draftId',accepted,
    'version',1,'profileVersion',1,'confirmCapacity',true));
  row_data:=private.read_drafts(owner_id,'drafts.get',jsonb_build_object('id',original));
  perform pg_temp.expect(row_data=preview||'{"profileChanged":true}'::jsonb
    and private.draft_view(owner_id,task_id)=task_view,'Return the whole original draft without changing a task');
  perform pg_temp.expect(not (private.draft_view(owner_id,accepted)?'profileChanged')
    and private.draft_view(other_id,original) is null,'Published draft retains its receipt, other users see nothing');
  fresh:=(private.write_domain(owner_id,'work.edit','{"version":2}')->>'id')::uuid;
  perform pg_temp.expect(not (private.draft_view(owner_id,fresh)?'profileChanged'),
    'Opening the current profile produces an editable draft');
  perform private.write_domain(owner_id,'work.pause','{"version":2}');
  perform pg_temp.expect(private.draft_view(owner_id,fresh)@>'{"profileChanged":true}'::jsonb,
    'A paused profile cannot be silently reactivated from its history');
  update private.drafts set stage='DELETED' where id=original;
  perform pg_temp.expect(private.draft_view(owner_id,original) is null,'Deleting a prior conversation hides it');
end $history$;
