-- Keep the public boundary in step with the mobile preview and Edge checks.
do $check$
declare value text;
begin
  foreach value in array array[
    'Časovi 2 sata',
    'Часови 2 × 45 минута',
    'Časovi 2 osobe',
    'U ponedeljak, 20. 12. 2027. u 17 h.',
    'Površina 45 kvadrata.',
    'Ширина 100 cm',
    'Radovi 3 radnika',
    'Časovi 500–700 dinara',
    'Projekat interne ulice duge oko 370 metara.'
  ] loop
    perform pg_temp.expect(private.public_text_reason(value,'TASK') is null,'public quantity or time '||value);
  end loop;
  foreach value in array array[
    'Улица Пример 21, радови 3 радника',
    'Primerova 24/2',
    'Časovi 2 sata. Primerova 24.',
    'Probu radimo u Primerovoj 24.',
    'Ulica Omladine 24 sat vremena.',
    'Bulevar Omladine 24 metra do škole.',
    'Mihajla Pupina 25 kutija',
    'Kod Primerove 24 u 17 h.',
    'Ulica 12. aprila 24',
    'Adresa Časovi 2 sata'
  ] loop
    perform pg_temp.expect(private.public_text_reason(value,'TASK')='PRIVATE_ADDRESS','street and house number '||value);
  end loop;
  perform pg_temp.expect(private.public_text_reason('Površina 45 kvadrata. primer@example.invalid','TASK')='CONTACT','contact with a measurement');
end
$check$;
