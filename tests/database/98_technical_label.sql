-- Mirror the technical label cases in tests/moderation using synthetic text.
do $checks$
declare
  item text;
  notice_text constant text := 'Stranica ne radi (greška 404).';
begin
  foreach item in array array[
    'Ne radi kontakt stranica na sajtu (greška 404).',
    'Potrebno je otkloniti „grešku 404“ i omogućiti pristup kontakt stranici.',
    'Страница пријављује „Грешка 500”.',
    'Prikazuje se poruka "greška 404".',
    'Ne radi stranica „Kontakt“ (poruka „greška 404“).',
    'Server trenutno prijavljuje [greška 503].',
    'Sajt prikazuje grešku br. 404.',
    'Otkloniti grešku broj 500.',
    'Код грешке 403…',
    'Problem sa pristupom (greška 401), potom „greška 403“.'
  ] loop
    perform pg_temp.expect(private.public_text_reason(item,'TASK') is null,'technical code in description');
    perform pg_temp.expect(private.public_text_reason(item,'BIO') is null,'technical code in bio');
  end loop;

  foreach item in array array[
    'Ulica Izmišljena 17',
    'Улица Измишљена 404',
    'Adresa Greška br. 500',
    'Ulica Greška broj 404',
    '(Ulica Greška 404).',
    'Primerova 24',
    'Stan 404',
    'Ulaz 503',
    'Greška 404a',
    'Greška br. 404a',
    'Greška 404/3',
    'Greška 404-1',
    'Greška 404/500',
    '45.12345, 20.12345'
  ] loop
    perform pg_temp.expect(private.public_text_reason(item,'TASK')='PRIVATE_ADDRESS','address or number suffix');
    perform pg_temp.expect(private.public_text_reason(notice_text||' '||item,'TASK')='PRIVATE_ADDRESS','address after technical code');
    perform pg_temp.expect(private.public_text_reason(item||'; '||notice_text,'TASK')='PRIVATE_ADDRESS','address before technical code');
  end loop;

  foreach item in array array['primer@example.invalid','060 000 0000'] loop
    perform pg_temp.expect(private.public_text_reason(notice_text||' '||item,'TASK')='CONTACT','contact after technical code');
  end loop;
end
$checks$;
