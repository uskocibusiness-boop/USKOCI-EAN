-- A page is limited after visibility checks, not before them. The same
-- boundary must survive hidden entries, ties, and a new arrival in the meantime.
do $$
declare
  a uuid:=pg_temp.person('Aleksa'); b uuid:=pg_temp.person('Milica');
  first_page jsonb; next_page jsonb; cursor_id uuid; last_id uuid;
  visible jsonb; seen jsonb;
begin
  insert into private.alert_events(recipient_id,kind,data,dedupe_key,created_at,expires_at)
    select a,'ACCOUNT','{}','receipt:'||n,now()-interval '10 minutes',
      case when n%4=0 then now()-interval '1 minute' end
      from generate_series(1,64) n;
  insert into private.alert_events(recipient_id,kind,data,dedupe_key,created_at,expires_at)
    select a,'ACCOUNT','{}','old:'||n,now()-interval '3 minutes',now()-interval '1 minute'
      from generate_series(1,55) n;
  insert into private.alert_events(recipient_id,kind,data,dedupe_key)
    values(b,'ACCOUNT','{}','foreign:1') returning id into last_id;
  select jsonb_agg(e.id order by e.created_at desc,e.id desc) into visible
    from private.alert_events e where e.recipient_id=a and e.expires_at is null;
  first_page:=private.read_alerts(a,'alerts.list','{"limit":25}');
  perform pg_temp.expect(first_page->>'hasMore'='true'
    and first_page->>'through'=visible->>0 and first_page->>'unread'='48'
    and jsonb_array_length(first_page->'items')=25,'limit after visibility and own recipient filter');
  cursor_id:=(first_page#>>'{items,24,id}')::uuid;
  insert into private.alert_events(recipient_id,kind,data,dedupe_key)
    values(a,'ACCOUNT','{}','new:1');
  next_page:=private.read_alerts(a,'alerts.list',jsonb_build_object('through',first_page->'through','before',cursor_id,'limit',25));
  select jsonb_agg(item->'id' order by n) into seen
    from jsonb_array_elements((first_page->'items')||(next_page->'items')) with ordinality x(item,n);
  perform pg_temp.expect(next_page->>'hasMore'='false' and seen=visible
    and next_page->>'through'=first_page->>'through' and next_page->>'unread'='49','ordered once, stable past the first page');
  begin
    perform private.read_alerts(a,'alerts.list',jsonb_build_object('through',last_id));
    raise exception 'Expected an invalid foreign boundary';
  exception when raise_exception then
    if sqlerrm<>'UNAVAILABLE' then raise; end if;
  end;
end $$;
