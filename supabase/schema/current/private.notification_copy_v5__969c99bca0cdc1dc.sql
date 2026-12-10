CREATE OR REPLACE FUNCTION private.notification_copy_v5(p_text text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case p_text
    when 'Nova prilika koja može da Vam odgovara' then 'Pojavio se novi zadatak za Vas'
    when 'Nova prilika koja ti može odgovarati' then 'Pojavio se novi zadatak za Vas'
    when 'Pregledajte svoju prijavu pre nastavka.' then 'Pregledajte svoju prijavu pre nastavka.'
    when 'Imate novu prijavu za Zadatak.' then 'Imate novu prijavu za Zadatak.'
    when 'Pregledajte aktuelne uslove prijave.' then 'Pregledajte aktuelne uslove prijave.'
    when 'Potreba je otkazana' then 'Zadatak je otkazan'
    when 'Narucilac je otkazao Potrebu za koju ste poslali prijavu.' then 'Zadatak za koji imate prijavu je otkazan.'
    when 'Naručilac je potvrdio završetak.' then 'Završetak Dogovora je potvrđen.'
    when 'Naručilac je pregledao Vašu prijavu.' then 'Vaša prijava je pregledana.'
    when 'Završetak čeka Vašu potvrdu' then 'Završetak čeka Vašu potvrdu'
    when 'Uskočer je označio Dogovor kao završen.' then 'Dogovor je označen kao završen.'
    when 'Pogledajte predlog i odgovorite u Dogovoru.' then 'Pogledajte predlog i odgovorite u Dogovoru.'
    when 'Otvorite Dogovor da vidite prijavljeni problem.' then 'Otvorite Dogovor da vidite prijavljeni problem.'
    when 'Pogledajte važeće uslove u Dogovoru.' then 'Pogledajte važeće uslove u Dogovoru.'
    when 'Naručilac je odgovorio na Vaše pitanje.' then 'Stigao je odgovor na Vaše pitanje.'
    when 'Uskočer je postavio anonimno pitanje o Zadatku.' then 'Stiglo je anonimno pitanje o Zadatku.'
    when 'Vaša prijava je izabrana' then 'Vaša prijava je izabrana'
    when 'Otvorite Dogovor za detalje zadatka.' then 'Otvorite Dogovor za detalje zadatka.'
    when 'Imate novu poruku u Dogovoru.' then 'Imate novu poruku u Dogovoru.'
    when 'Dobili ste ocenu za završen Dogovor.' then 'Stigla je ocena za završen Dogovor.'
    when 'Prijava je povucena' then 'Prijava je povučena'
    when 'Uskocer je povukao prijavu za Vasu Potrebu.' then 'Jedna prijava za Vaš Zadatak je povučena.'
    when 'Otvorite za trenutne informacije.' then 'Otvorite za trenutne informacije.'
    else p_text
  end;
$function$
