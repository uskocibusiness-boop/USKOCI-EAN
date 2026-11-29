-- Read only. No publish or execution. Keep all privacy gates closed.
with candidate(code,state) as (values
 ('ACCOUNT_IDENTITY', 'REVIEW'),
 ('PROFILE_DATA', 'REVIEW'),
 ('AI_VOLATILE', 'REVIEW'),
 ('NEED_PUBLIC', 'REVIEW'),
 ('NEED_SENSITIVE', 'UNRESOLVED'),
 ('RESPONSES_SELECTION', 'REVIEW'),
 ('PRESELECTION_QA', 'REVIEW'),
 ('AGREEMENT_CORE', 'REVIEW'),
 ('AGREEMENT_MESSAGES', 'REVIEW'),
 ('AGREEMENT_REVIEWS', 'UNRESOLVED'),
 ('MEDIA_OBJECTS', 'REVIEW'),
 ('AUDIT_SECURITY_LOGS', 'REVIEW'),
 ('LEGAL_CONSENT', 'REVIEW'),
 ('COMMAND_LEDGERS', 'UNRESOLVED'),
 ('NOTIFICATION_DELIVERY', 'UNRESOLVED')
), required as (select code from private.retention_data_classes where active and required)
select (select count(*) from required) as required_count,
 (select count(*) from candidate) as candidate_count,
 (select count(*) from candidate c join required r using(code)) as covered_count,
 (select count(*) from required r where not exists(select 1 from candidate c where c.code=r.code)) as missing_count,
 (select count(*) from candidate c where not exists(select 1 from required r where r.code=c.code)) as extra_count,
 (select count(*) from candidate where state='UNRESOLVED') as unresolved_count,
 false as publishable, false as execution_enabled;
