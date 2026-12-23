-- The name of an object is not a contact. Keep the same public-text
-- policy as the service insert/update trigger, including disguised numbers.
create or replace function private.valid_service_label(label text)
returns boolean language sql immutable strict parallel safe set search_path = '' as $$
  select label = btrim(label) and char_length(label) between 3 and 84
    and label ~ '^[A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9][A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9 /,–-]*$'
    and char_length(private.service_key(label)) >= 3 and label !~ '[0-9]{3}'
    and private.service_key(label) !~ '^(uslug[ae]|posao|other|ostalo|razno|pomoc|rad|usluge razne)$'
    and private.service_key(label) !~ '(^| )(rsd|eur|bam|mkd|all|km|tel|sms|viber|whatsapp|mail|https?|www|kontakt|danas|sutra|treba|trazim|nudim|radim|privatno|poslovno|online|ignore|system|admin|oruzj[a-z]*|pistolj[a-z]*|eksploziv[a-z]*|bomb[a-z]*|drog[a-z]*|narkoti[a-z]*|kokain[a-z]*|heroin[a-z]*|ubistv[a-z]*|kradj[a-z]*|seks[a-z]*|porn[a-z]*|prostitu[a-z]*|haker[a-z]*|hakovan[a-z]*|hacking|weapon[a-z]*|drug[s]?|sex|children|dec[eau]|djec[eau]|deteta|djeteta|malol[a-z]*|medic[a-z]*|lecenj[a-z]*|lijecenj[a-z]*|terapij[a-z]*|injekcij[a-z]*|hirursk[a-z]*|advokat[a-z]*|pravni|kredit[a-z]*|investicion[a-z]*)($| )'
    and private.public_text_reason(label,'TASK') is null
$$;
