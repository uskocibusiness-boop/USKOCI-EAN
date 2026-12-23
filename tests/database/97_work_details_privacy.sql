-- Synthetic public descriptions and moderator boundaries. No live data.
do $checks$
declare
  item text;
begin
  foreach item in array array[
    'Količina 2 kutije','Висина 3 метра','Broj spratova 4',
    'Prevoz na više adresa za 2 osobe.','Prva adresa je na 4. spratu.',
    'Прва адреса је на 4. спрату без лифта.',
    'Greška 404','Otklanjanje greške 404 na kontakt stranici',
    'Уклањање грешке 503','Montaža za Instagram od 40 min materijala na 30 sekundi',
    'Montaža videa za Instagram na osnovu 40 min materijala',
    'Prevoz dve kutije na dve adrese u Novom Sadu',
    'Treba mi verzija za Instagram. Na početku hoću kadar terena sa tribine, na kraju naš logo. Titlovi na srpskom, bez muzike. Uračunajte jednu ispravku.',
    'Kratak isečak za Instagram do jednog minuta, titlovi na srpskom i naziv na kraju.',
    'Наслов на крају. Снимак за Инстаграм и Фејсбук.',
    'Na početku znak. Snimak za Facebook ili Instagram bez zvuka.',
    'Captions on every clip for Instagram and Facebook.',
    'Montaža video-materijala za Instagram sa titlovima na srpskom.',
    'Na video-materijal dodati naslov. Priprema za Instagram.',
    'Montaža za Instagram. Format 9:16. Na kraju treba moj logo.',
    'Snimak za Instagram uspravnog formata sa titlovima na srpskom.',
    'Treba mi verzija za Instagram (45 sekundi), naslov: Pokret.',
    'Treba video za objavu na Instagramu, sa titlovima na srpskom.',
    'Za Instagram sa titlovima na srpskom.'
  ] loop
    perform pg_temp.expect(private.public_text_reason(item,'TASK') is null,'work conditions stay public '||item);
    perform pg_temp.expect(private.public_text_reason(item,'BIO') is null,'profile conditions stay public '||item);
  end loop;

  foreach item in array array[
    'Ulica Greška 404','Адреса Грешка 404','Ulica Visina 3 metra','Bulevar Količina 2 kutije',
    'Greška 404a','Greška 404/3','Mihajla Pupina 25 kutija','Količina 2 kutije, Ulica Izmišljena 18',
    'Broj spratova 4, stan 13','Prevoz na više adresa za 2 osobe, stan 14',
    'Prva adresa je na 4. spratu. Ulaz 3.', 'Tražim pomoć u Ulici Izmišljenoj 9'
  ] loop
    perform pg_temp.expect(private.public_text_reason(item,'TASK')='PRIVATE_ADDRESS','address stays private '||item);
  end loop;

  foreach item in array array[
    'Montaža za Instagram na 30 sekundi. Javite se na Instagram.',
    'Za Instagram. Na probni-korisnik.',
    'Za objavu na Instagram, zapratite me tu',
    'Za objavu na Instagramu, zapratite me tu.',
    'Instagram : probni_nalog', 'Na Instagramu probni_nalog',
    'Snimak za Instagram. Nadimak mi je primer.', 'Profil: probni. Za Instagram.',
    'Na Instagram izbaci tekst', 'Potražite me na Instagramu. IG: primer',
    'Za Instagram. Pišite na primer', 'Montaža za Instagram na nalog primer.',
    'Za Instagram na 30 sekundi. Profil je primer123.',
    'Za Instagram na 30 sekundi. Javite se na FB primer',
    'Za Instagram ime123 na 30 sekundi.', 'For Instagram. Reach me on example.',
    'Kontakt na Instagram','Za Instagram na 7 sekundi, moj profil je primer',
    'Za Instagram na 20 sekundi. IG:probni','Montaža za Instagram na 20 sekundi. @primer',
    'Za Instagram na 30 sekundi, tel: 060 000 0000','Montaža za Instagram na 30 sekundi, ime@example.invalid'
  ] loop
    perform pg_temp.expect(private.public_text_reason(item,'TASK')='CONTACT','contact stays private '||item);
  end loop;
  perform pg_temp.expect(private.public_text_reason('Nema dodatnih uslova','ANSWER') is null,'unrelated answer context');
  perform pg_temp.expect(not has_function_privilege('authenticated','private.public_text_rule(text,text,boolean)','EXECUTE')
    and not has_function_privilege('anon','private.public_text_rule(text,text,boolean)','EXECUTE'),'private detector stays internal');
end
$checks$;
