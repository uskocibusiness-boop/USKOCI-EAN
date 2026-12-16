-- Owner, 16.12.2026: LAB AI budget ceiling raised from 10 to 20 USD.
begin;
alter table private.ai_test_budget_v5 drop constraint ai_test_budget_v5_ceiling_microusd_check;
alter table private.ai_test_budget_v5 add constraint ai_test_budget_v5_ceiling_microusd_check
  check (ceiling_microusd = any (array[5000000::bigint, 10000000::bigint, 20000000::bigint, 100000000::bigint]));
update private.ai_test_budget_v5 set ceiling_microusd = 20000000 where singleton;
commit;
