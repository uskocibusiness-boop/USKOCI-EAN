-- Mirror the Edge checks for the merchant declaration and a street or
-- square whose house number includes a letter. All examples are synthetic.
do $checks$
declare
  item text;
  field text;
  offer constant text := 'Kao trgovac radim 3D štampu.';
begin
  foreach field in array array['BIO','TASK'] loop
    foreach item in array array[
      offer, 'Као трговац радим 3Д штампу.',
      'Trgovac sam i izrađujem predmete 3D štampom.', 'Kao trgovac nudim 2 usluge.'
    ] loop
      perform pg_temp.expect(private.public_text_reason(item,field) is null,'merchant declaration with quantity');
    end loop;

    foreach item in array array[
      'Trg primera 3D', 'На Тргу примера 3Д', 'УЛИЦА ПРИМЕРА 18', 'Od Trga primera br. 3D', 'Trgovačka 18',
      'Trgu primera, 3D', 'Ulica Trgovac 3D', 'Trg primera 3/4', 'Bulevar primera 18'
    ] loop
      perform pg_temp.expect(private.public_text_reason(item,field)='PRIVATE_ADDRESS','synthetic address with number '||item);
      perform pg_temp.expect(private.public_text_reason(offer||' '||item,field)='PRIVATE_ADDRESS','synthetic address after merchant declaration '||item);
    end loop;

    foreach item in array array['060 000 0000','test@primer.invalid','ЗОВИТЕ НА 060 000 0000'] loop
      perform pg_temp.expect(private.public_text_reason(offer||' '||item,field)='CONTACT','contact after merchant declaration');
    end loop;
  end loop;
end
$checks$;
