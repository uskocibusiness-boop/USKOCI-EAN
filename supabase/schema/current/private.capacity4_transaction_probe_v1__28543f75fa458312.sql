CREATE OR REPLACE PROCEDURE private.capacity4_transaction_probe_v1()
 LANGUAGE plpgsql
AS $procedure$
declare first_transaction bigint;
begin
 if exists(select 1 from private.capacity4_transaction_probe where phase='after')then return;end if;
 first_transaction:=pg_catalog.txid_current();
 insert into private.capacity4_transaction_probe(phase,transaction_id)values('before',first_transaction)
 on conflict(phase)do update set transaction_id=excluded.transaction_id,observed_at=pg_catalog.clock_timestamp();
 commit;
 if pg_catalog.txid_current()=first_transaction then raise exception 'CAPACITY4_PROBE_TRANSACTION_NOT_CHANGED';end if;
 insert into private.capacity4_transaction_probe(phase,transaction_id)values('after',pg_catalog.txid_current());
 commit;
end $procedure$
