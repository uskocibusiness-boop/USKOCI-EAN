-- A private address stays private across scripts, without turning
-- ordinary weights, times or technical labels into a blocked address.
do $checks$
declare
  zero_cp integer;
  digits text;
  item text;
begin
  foreach zero_cp in array array[48,1632,2406,2534,71386,73184,124401,130032] loop
    select string_agg(chr(zero_cp+i),'' order by i) into digits
    from generate_series(0,9) as d(i);
    foreach item in array array['Улица Пример 24','Ulica Primer 24','Стан 24','Primerova 24'] loop
      perform pg_temp.expect(private.public_text_reason(translate(item,'0123456789',digits),'TASK')='PRIVATE_ADDRESS','unit or street number');
    end loop;
    foreach item in array array['Кутије од 14 kg','Početak u 16:30','Greška 404','Količina 2 kutije'] loop
      perform pg_temp.expect(private.public_text_reason(translate(item,'0123456789',digits),'TASK') is null,'public measurement');
    end loop;
  end loop;
end
$checks$;
