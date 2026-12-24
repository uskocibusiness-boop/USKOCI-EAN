-- Current publisher queue and current/closed private conversation. A notice
-- must still be able to open the historical application in either account.
do $$
declare
  owner_id uuid:=pg_temp.person('Ana');
  a uuid:=pg_temp.person('Jana','RS',true);
  b uuid:=pg_temp.person('Lana','RS',true);
  c uuid:=pg_temp.person('Maja','RS',true);
  d uuid:=pg_temp.person('Petar','RS',true);
  job uuid:=pg_temp.task(owner_id);
  x uuid:=pg_temp.apply_for(a,job);
  y uuid:=pg_temp.apply_for(b,job);
  z uuid:=pg_temp.apply_for(c,job);
  w uuid:=pg_temp.apply_for(d,job);
  ask jsonb:=jsonb_build_object('taskId',job,'limit',1,'firstSubmitted',true,'omitWithdrawn',true);
  rows jsonb;
begin
  update private.applications set applied_at=now()-interval '10 minutes' where id=x;
  update private.applications set applied_at=now()-interval '8 minutes' where id=y;
  perform pg_temp.expect(private.read_domain(a,'messages.thread',jsonb_build_object('id',x))
    @> '{"waitingForOwner":true,"writable":false,"last":null}', 'wait only for a possible first message');
  perform pg_temp.expect(private.read_domain(owner_id,'messages.thread',jsonb_build_object('id',x))
    @> '{"waitingForOwner":false,"writable":true}', 'publisher may start immediately');
  perform private.write_domain(a,'applications.withdraw',jsonb_build_object('id',x,'version',1));
  rows:=private.read_domain(owner_id,'applications.list',ask);
  perform pg_temp.expect(jsonb_array_length(rows)=1 and rows#>>'{0,id}'=y::text,'remove before limit');
  perform pg_temp.expect(private.read_domain(owner_id,'applications.list',ask||jsonb_build_object('limit',20))
    @> jsonb_build_array(jsonb_build_object('id',y)) and
    jsonb_array_length(private.read_domain(owner_id,'applications.list',ask||jsonb_build_object('limit',20)))=3,
    'exclude only the withdrawal from the new queue');
  perform pg_temp.expect(private.read_domain(owner_id,'applications.list',jsonb_build_object('taskId',job))
    @> jsonb_build_array(jsonb_build_object('id',x,'state','WITHDRAWN')) and
    private.read_domain(owner_id,'applications.get',jsonb_build_object('id',x))->>'state'='WITHDRAWN' and
    private.read_domain(a,'applications.mine','{}')#>>'{0,state}'='WITHDRAWN','legacy history and notice stay accessible');
  perform pg_temp.expect(private.read_domain(a,'messages.thread',jsonb_build_object('id',x))
    @> '{"waitingForOwner":false,"writable":false}', 'a withdrawal closes an empty conversation');
  perform private.write_domain(owner_id,'applications.decline',jsonb_build_object('id',y,'version',1));
  perform pg_temp.expect(private.read_domain(b,'messages.thread',jsonb_build_object('id',y))
    @> '{"waitingForOwner":false,"writable":false}', 'declined applicant is not waiting');
  perform private.write_domain(owner_id,'messages.send',jsonb_build_object('id',z,'text','Dogovorimo termin.'));
  perform pg_temp.expect(private.read_domain(c,'messages.thread',jsonb_build_object('id',z))
    @> '{"waitingForOwner":false,"writable":true}', 'a first message enables replies');
  perform private.write_domain(owner_id,'tasks.cancel',jsonb_build_object('id',job,'confirm',true,
    'version',(select version from private.jobs where id=job)));
  perform pg_temp.expect(private.read_domain(d,'messages.thread',jsonb_build_object('id',w))
    @> '{"waitingForOwner":false,"writable":false}', 'not waiting after task cancellation');
end $$;
