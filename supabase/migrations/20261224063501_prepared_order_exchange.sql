-- Preparation to order may end with customer pickup at the provider.
-- Existing on-site work stays on-site. As with workshop jobs, only an
-- accepted plan with an explicit handoff can extend the catalogue modes.
update private.services
   set exchange=true
 where id='a1300000-0000-4000-8000-000000000285' -- Priprema torti i kolača
   and source='SYSTEM' and kind='SERVICE' and modes='{ON_SITE}' and not exchange;
