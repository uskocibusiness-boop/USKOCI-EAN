-- A movable item can be brought to the provider. Keep every ID, existing
-- on-site offer and current subscription unchanged. The second mode still
-- requires an explicit handoff, accepted through resolve_service. Only an
-- accepted plan can add it to modes, and the normal city/shipping check applies.
update private.services
  set exchange=true
  where source='SYSTEM' and kind='SERVICE' and modes='{ON_SITE}' and not exchange
    and id in (
      'a1300000-0000-4000-8000-000000000072', -- Popravka nameštaja
      'a1300000-0000-4000-8000-000000000074', -- Tapaciranje nameštaja
      'a1300000-0000-4000-8000-000000000089', -- Dubinsko čišćenje nameštaja i dušeka
      'a1300000-0000-4000-8000-000000000092', -- Pranje tepiha
      'a1300000-0000-4000-8000-000000000093', -- Pranje i peglanje veša
      'a1300000-0000-4000-8000-000000000193', -- Servis računara
      'a1300000-0000-4000-8000-000000000194', -- Servis laptopova
      'a1300000-0000-4000-8000-000000000195', -- Servis mobilnih telefona
      'a1300000-0000-4000-8000-000000000196', -- Servis štampača
      'a1300000-0000-4000-8000-000000000230', -- Fotografisanje proizvoda
      'a1300000-0000-4000-8000-000000000307', -- Pranje automobila
      'a1300000-0000-4000-8000-000000000308', -- Dubinsko čišćenje automobila
      'a1300000-0000-4000-8000-000000000309', -- Poliranje automobila
      'a1300000-0000-4000-8000-000000000310', -- Servis automobila
      'a1300000-0000-4000-8000-000000000311', -- Zamena pneumatika
      'a1300000-0000-4000-8000-000000000312', -- Servis motocikala
      'a1300000-0000-4000-8000-000000000313', -- Servis bicikala
      'a1300000-0000-4000-8000-000000000314', -- Servis električnih trotineta
      'a1300000-0000-4000-8000-000000000316', -- Servis veš-mašina
      'a1300000-0000-4000-8000-000000000317', -- Servis mašina za sudove
      'a1300000-0000-4000-8000-000000000318', -- Servis frižidera
      'a1300000-0000-4000-8000-000000000319', -- Servis šporeta
      'a1300000-0000-4000-8000-000000000320', -- Servis malih kućnih aparata
      'a1300000-0000-4000-8000-000000000340', -- Bravarski radovi
      'a1300000-0000-4000-8000-000000000341', -- Zavarivanje
      'a1300000-0000-4000-8000-000000000342', -- Obrada metala
      'a1300000-0000-4000-8000-000000000373', -- Servis mašina za sušenje veša
      'a1300000-0000-4000-8000-000000000374', -- Popravka i krpljenje pneumatika
      'a1300000-0000-4000-8000-000000000379' -- Digitalizacija štampanih fotografija
    );
