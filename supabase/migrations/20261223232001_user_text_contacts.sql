-- The four user-written channels (application notes, pre-selection chat,
-- questions/answers and reviews) may contain contact details. Other rules
-- still run even when an email, phone number or link is present.
-- Keep the existing strict public_text_reason API for notification titles.
create function private.public_text_rule(value text, kind text, check_contact boolean)
returns text language plpgsql immutable parallel safe set search_path = '' as $fn$
declare
  raw text;
  words text;
  counted text;
  address text;
  has_number boolean;
  street_suffix constant text := $re$\y(?:[a-z]{3,}(?:ovic[ae]|evic[ae]|ick[aeiou]|sk[aeiou]|[oe]v(?:[aeiu]|oj)|inoj|ino|ina|insk[aeiou]|ansk[aeiou]|ceva|cevoj)|cara dusana|vojvode stepe|kralja petra|kralja milana|kralja aleksandra|kneza milosa|knez mihailov[ae]|kraljice marije)\s+(?:(?:br|broj|nr)\.?\s*)?\d{1,4}[a-d]?(?:\/\d+)?\y(?![.,]\d|\s*(?:km|kg|m2|m²|m|rsd|eur|bam|mkd|all|din|h|sati|sat|osob|ljudi|€)\y)$re$;
  unit constant text := '(?:rsd|din(?:ara|ari)?|eur(?:o|a|ov)?|evr(?:a|o)|bam|km|maraka|mkd|den(?:ari|ara)?|all|leke?|€)';
  amount constant text := '(?:[1-9]\d{0,8}|[1-9]\d{0,2}(?:[ .,]\d{3}){1,2}|0)(?:[.,]\d{1,2})?';
  money_after constant text := '(?<![\d.,])' || amount || '\s*' || unit || '(?![a-z])';
  money_before constant text := '(?<![a-z])' || unit || '\s*' || amount || '(?!\d|[.,]\d)';
begin
  if value is null or value !~ '[^[:space:]]' or coalesce(kind, '') not in ('QUESTION','ANSWER','RATING','TASK','BIO') then
    return 'INVALID_TEXT';
  end if;

  raw := lower(regexp_replace(normalize(value, NFKC),
    U&'[\00AD\061C\180E\200B-\200F\202A-\202E\2060-\206F\FE00-\FE0F\FEFF]', '', 'g'));
  -- Under the C locale lower() only folds ASCII. Apply the same case
  -- mapping before the existing transliteration in every UTF-8 database.
  if octet_length(raw)<>char_length(raw) then
    raw := translate(raw,'ČĆŠŽËÇĐАБВГДЕЖЗИКЛМНОПРСТУФХЦШЧЋЃЌЅЈЀЍЂЏЉЊ','čćšžëçđабвгдежзиклмнопрстуфхцшчћѓќѕјѐѝђџљњ');
  end if;
  raw := translate(replace(replace(replace(replace(replace(raw,
    'ђ','dj'),'đ','dj'),'џ','dz'),'љ','lj'),'њ','nj'),
    'čćšžëçабвгдезиклмнопрстуфхцшжчћѓќѕјѐѝ٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹',
    'ccszecabvgdeziklmnoprstufhcszccgksjei01234567890123456789');
  -- Normalize decimal digits in the private scratch value only, before any
  -- address, contact, quantity or word checks. Unicode 17.0, property Nd,
  -- ten values in each of the 76 non-ASCII sets in code point order.
  if octet_length(raw) <> char_length(raw) then
    raw := translate(raw,
      U&'\0660\0661\0662\0663\0664\0665\0666\0667\0668\0669' ||
      U&'\06F0\06F1\06F2\06F3\06F4\06F5\06F6\06F7\06F8\06F9' ||
      U&'\07C0\07C1\07C2\07C3\07C4\07C5\07C6\07C7\07C8\07C9' ||
      U&'\0966\0967\0968\0969\096A\096B\096C\096D\096E\096F' ||
      U&'\09E6\09E7\09E8\09E9\09EA\09EB\09EC\09ED\09EE\09EF' ||
      U&'\0A66\0A67\0A68\0A69\0A6A\0A6B\0A6C\0A6D\0A6E\0A6F' ||
      U&'\0AE6\0AE7\0AE8\0AE9\0AEA\0AEB\0AEC\0AED\0AEE\0AEF' ||
      U&'\0B66\0B67\0B68\0B69\0B6A\0B6B\0B6C\0B6D\0B6E\0B6F' ||
      U&'\0BE6\0BE7\0BE8\0BE9\0BEA\0BEB\0BEC\0BED\0BEE\0BEF' ||
      U&'\0C66\0C67\0C68\0C69\0C6A\0C6B\0C6C\0C6D\0C6E\0C6F' ||
      U&'\0CE6\0CE7\0CE8\0CE9\0CEA\0CEB\0CEC\0CED\0CEE\0CEF' ||
      U&'\0D66\0D67\0D68\0D69\0D6A\0D6B\0D6C\0D6D\0D6E\0D6F' ||
      U&'\0DE6\0DE7\0DE8\0DE9\0DEA\0DEB\0DEC\0DED\0DEE\0DEF' ||
      U&'\0E50\0E51\0E52\0E53\0E54\0E55\0E56\0E57\0E58\0E59' ||
      U&'\0ED0\0ED1\0ED2\0ED3\0ED4\0ED5\0ED6\0ED7\0ED8\0ED9' ||
      U&'\0F20\0F21\0F22\0F23\0F24\0F25\0F26\0F27\0F28\0F29' ||
      U&'\1040\1041\1042\1043\1044\1045\1046\1047\1048\1049' ||
      U&'\1090\1091\1092\1093\1094\1095\1096\1097\1098\1099' ||
      U&'\17E0\17E1\17E2\17E3\17E4\17E5\17E6\17E7\17E8\17E9' ||
      U&'\1810\1811\1812\1813\1814\1815\1816\1817\1818\1819' ||
      U&'\1946\1947\1948\1949\194A\194B\194C\194D\194E\194F' ||
      U&'\19D0\19D1\19D2\19D3\19D4\19D5\19D6\19D7\19D8\19D9' ||
      U&'\1A80\1A81\1A82\1A83\1A84\1A85\1A86\1A87\1A88\1A89' ||
      U&'\1A90\1A91\1A92\1A93\1A94\1A95\1A96\1A97\1A98\1A99' ||
      U&'\1B50\1B51\1B52\1B53\1B54\1B55\1B56\1B57\1B58\1B59' ||
      U&'\1BB0\1BB1\1BB2\1BB3\1BB4\1BB5\1BB6\1BB7\1BB8\1BB9' ||
      U&'\1C40\1C41\1C42\1C43\1C44\1C45\1C46\1C47\1C48\1C49' ||
      U&'\1C50\1C51\1C52\1C53\1C54\1C55\1C56\1C57\1C58\1C59' ||
      U&'\A620\A621\A622\A623\A624\A625\A626\A627\A628\A629' ||
      U&'\A8D0\A8D1\A8D2\A8D3\A8D4\A8D5\A8D6\A8D7\A8D8\A8D9' ||
      U&'\A900\A901\A902\A903\A904\A905\A906\A907\A908\A909' ||
      U&'\A9D0\A9D1\A9D2\A9D3\A9D4\A9D5\A9D6\A9D7\A9D8\A9D9' ||
      U&'\A9F0\A9F1\A9F2\A9F3\A9F4\A9F5\A9F6\A9F7\A9F8\A9F9' ||
      U&'\AA50\AA51\AA52\AA53\AA54\AA55\AA56\AA57\AA58\AA59' ||
      U&'\ABF0\ABF1\ABF2\ABF3\ABF4\ABF5\ABF6\ABF7\ABF8\ABF9' ||
      U&'\FF10\FF11\FF12\FF13\FF14\FF15\FF16\FF17\FF18\FF19' ||
      U&'\+0104A0\+0104A1\+0104A2\+0104A3\+0104A4\+0104A5\+0104A6\+0104A7\+0104A8\+0104A9' ||
      U&'\+010D30\+010D31\+010D32\+010D33\+010D34\+010D35\+010D36\+010D37\+010D38\+010D39' ||
      U&'\+010D40\+010D41\+010D42\+010D43\+010D44\+010D45\+010D46\+010D47\+010D48\+010D49' ||
      U&'\+011066\+011067\+011068\+011069\+01106A\+01106B\+01106C\+01106D\+01106E\+01106F' ||
      U&'\+0110F0\+0110F1\+0110F2\+0110F3\+0110F4\+0110F5\+0110F6\+0110F7\+0110F8\+0110F9' ||
      U&'\+011136\+011137\+011138\+011139\+01113A\+01113B\+01113C\+01113D\+01113E\+01113F' ||
      U&'\+0111D0\+0111D1\+0111D2\+0111D3\+0111D4\+0111D5\+0111D6\+0111D7\+0111D8\+0111D9' ||
      U&'\+0112F0\+0112F1\+0112F2\+0112F3\+0112F4\+0112F5\+0112F6\+0112F7\+0112F8\+0112F9' ||
      U&'\+011450\+011451\+011452\+011453\+011454\+011455\+011456\+011457\+011458\+011459' ||
      U&'\+0114D0\+0114D1\+0114D2\+0114D3\+0114D4\+0114D5\+0114D6\+0114D7\+0114D8\+0114D9' ||
      U&'\+011650\+011651\+011652\+011653\+011654\+011655\+011656\+011657\+011658\+011659' ||
      U&'\+0116C0\+0116C1\+0116C2\+0116C3\+0116C4\+0116C5\+0116C6\+0116C7\+0116C8\+0116C9' ||
      U&'\+0116D0\+0116D1\+0116D2\+0116D3\+0116D4\+0116D5\+0116D6\+0116D7\+0116D8\+0116D9' ||
      U&'\+0116DA\+0116DB\+0116DC\+0116DD\+0116DE\+0116DF\+0116E0\+0116E1\+0116E2\+0116E3' ||
      U&'\+011730\+011731\+011732\+011733\+011734\+011735\+011736\+011737\+011738\+011739' ||
      U&'\+0118E0\+0118E1\+0118E2\+0118E3\+0118E4\+0118E5\+0118E6\+0118E7\+0118E8\+0118E9' ||
      U&'\+011950\+011951\+011952\+011953\+011954\+011955\+011956\+011957\+011958\+011959' ||
      U&'\+011BF0\+011BF1\+011BF2\+011BF3\+011BF4\+011BF5\+011BF6\+011BF7\+011BF8\+011BF9' ||
      U&'\+011C50\+011C51\+011C52\+011C53\+011C54\+011C55\+011C56\+011C57\+011C58\+011C59' ||
      U&'\+011D50\+011D51\+011D52\+011D53\+011D54\+011D55\+011D56\+011D57\+011D58\+011D59' ||
      U&'\+011DA0\+011DA1\+011DA2\+011DA3\+011DA4\+011DA5\+011DA6\+011DA7\+011DA8\+011DA9' ||
      U&'\+011DE0\+011DE1\+011DE2\+011DE3\+011DE4\+011DE5\+011DE6\+011DE7\+011DE8\+011DE9' ||
      U&'\+011F50\+011F51\+011F52\+011F53\+011F54\+011F55\+011F56\+011F57\+011F58\+011F59' ||
      U&'\+016130\+016131\+016132\+016133\+016134\+016135\+016136\+016137\+016138\+016139' ||
      U&'\+016A60\+016A61\+016A62\+016A63\+016A64\+016A65\+016A66\+016A67\+016A68\+016A69' ||
      U&'\+016AC0\+016AC1\+016AC2\+016AC3\+016AC4\+016AC5\+016AC6\+016AC7\+016AC8\+016AC9' ||
      U&'\+016B50\+016B51\+016B52\+016B53\+016B54\+016B55\+016B56\+016B57\+016B58\+016B59' ||
      U&'\+016D70\+016D71\+016D72\+016D73\+016D74\+016D75\+016D76\+016D77\+016D78\+016D79' ||
      U&'\+01CCF0\+01CCF1\+01CCF2\+01CCF3\+01CCF4\+01CCF5\+01CCF6\+01CCF7\+01CCF8\+01CCF9' ||
      U&'\+01D7CE\+01D7CF\+01D7D0\+01D7D1\+01D7D2\+01D7D3\+01D7D4\+01D7D5\+01D7D6\+01D7D7' ||
      U&'\+01D7D8\+01D7D9\+01D7DA\+01D7DB\+01D7DC\+01D7DD\+01D7DE\+01D7DF\+01D7E0\+01D7E1' ||
      U&'\+01D7E2\+01D7E3\+01D7E4\+01D7E5\+01D7E6\+01D7E7\+01D7E8\+01D7E9\+01D7EA\+01D7EB' ||
      U&'\+01D7EC\+01D7ED\+01D7EE\+01D7EF\+01D7F0\+01D7F1\+01D7F2\+01D7F3\+01D7F4\+01D7F5' ||
      U&'\+01D7F6\+01D7F7\+01D7F8\+01D7F9\+01D7FA\+01D7FB\+01D7FC\+01D7FD\+01D7FE\+01D7FF' ||
      U&'\+01E140\+01E141\+01E142\+01E143\+01E144\+01E145\+01E146\+01E147\+01E148\+01E149' ||
      U&'\+01E2F0\+01E2F1\+01E2F2\+01E2F3\+01E2F4\+01E2F5\+01E2F6\+01E2F7\+01E2F8\+01E2F9' ||
      U&'\+01E4F0\+01E4F1\+01E4F2\+01E4F3\+01E4F4\+01E4F5\+01E4F6\+01E4F7\+01E4F8\+01E4F9' ||
      U&'\+01E5F1\+01E5F2\+01E5F3\+01E5F4\+01E5F5\+01E5F6\+01E5F7\+01E5F8\+01E5F9\+01E5FA' ||
      U&'\+01E950\+01E951\+01E952\+01E953\+01E954\+01E955\+01E956\+01E957\+01E958\+01E959' ||
      U&'\+01FBF0\+01FBF1\+01FBF2\+01FBF3\+01FBF4\+01FBF5\+01FBF6\+01FBF7\+01FBF8\+01FBF9',
      repeat('0123456789', 76));
  end if;
  words := private.service_key(raw);

  if words ~ $re$\y(?:ubicu|ubijem|ubijam|ubiti te|ke te ubijam|ke te pretepam|prebicu|pretuci|prebijem|prebijanje|polomicu|zapalic[u]|nacicu te|nacicu vas|razbicu ti|sacekacu te|sacekat cu te|slomicu ti|stradaces|platic[e]s mi|prijeti[mt]|ubij te|ubil te bom|pretepel te bom|grozim ti|do te vras|te vras|te rrah|i will (?:hurt|kill|beat|find)|i ll (?:hurt|kill|beat|find)|hurt you|kill you|break your|burn your|you will regret|you ll regret|i know where you live|znam gde zivis|znam gdje zivis|znam gde stanujes|ucenic[u]|ucijenit cu|ako ne platis objavicu)\y$re$ then
    return 'THREAT';
  end if;
  if words ~ $re$(?:\y(?:idiot\w*|budala|budalo|kreten\w*|moron\w*|retard\w*|glupak|glupaco|stoko|djubre|jebi\w*|jebem|mrs u|kurv\w*|gaduro|idi u kurac|glup si|lopov\w*|prevarant\w*|prase jedno|bednik\w*|baraba|lazov\w*|fuck\w*|asshole|bastard|stupid person|loser|budal\w*|osel si|bedak\w*|budalla\w*|maskara|legen|glupak\w*|skot\w*)\y|\y(?:samo (?:belci|bijelci|muskarci|zene|srbi|hrvati|albanci|pravoslavci|muslimani)|ne primam (?:zene|strance|rome|albance|srbe|hrvate)|no (?:foreigners|immigrants|women|men|muslims)|whites only|men only|women only)\y)$re$ then
    return 'ABUSE';
  end if;
  if words ~ $re$(?:\y(?:oruzj\w*|pistolj\w*|eksploziv\w*|bomb\w*|drog[aeuiom]*|narkoti\w*|kokain\w*|heroin\w*|ubistv\w*|kradj\w*|prostitu\w*|porn\w*|seksual\w*|hakovan\w*|hakuj\w*|hacking|weapons?|gun[s]?|drugs?|sex|kill|cocaine|stolen|steal|vjedhj\w*|arme|droge|oruzje|ukrad\w*|falsifik\w*)\y|\y(?:krijumcar\w*|prodaja (?:lekova|lijekova)|provala u|lazn\w* dokument\w*|prodaja naloga|pranje novca|kraden\w*|provaliti u|seksualn\w*|seks uslug\w*|falsifikat\w*|seksualne usluge|illegal weapons?|forged id|pornography|casino scam|money laundering|smuggling|paid sex|orozj\w*|eksploziv\w*|droga|droge|droge te paligjshme|vjedhje|arme zjarri|drogi|kradenje|ubijstvo)\y)$re$ then
    return 'UNSAFE';
  end if;
  if words ~ $re$(?:\y(?:iban|swift kod|jmbg|oib|emso|maticni broj|pasos broj|broj licne karte|bank account|credit card|cvv|otp|lozinka|password|broj kartice|broj racuna|pin kartice|pin kod|shifra|numer llogarie)\y|\y(?:rs|hr|si|ba|me|mk|al)\s*\d{2}(?:\s*\d){12,}\y)$re$ then
    return 'PRIVATE_DATA';
  end if;

  -- Remove only incontrovertible amount/measurement expressions in a scratch
  -- copy. Never edit the submitted text or erase a leading phone prefix.
  address := raw;
  has_number := raw ~ '\d';
  if has_number then
    address := regexp_replace(regexp_replace(raw, money_after, ' amount ', 'g'), money_before, ' amount ', 'g');
    address := regexp_replace(address, '\y(?:zidova|radova|casova|podova|prozora|sati|kutija|paketa|namestaja|namjestaja)\s+(?=\d)', ' ', 'g');
  end if;
  if words ~ $re$\y(?:tacn\w* adres\w*|tocn\w* adres\w*|cela adresa|kucni broj|broj ulaza|tacen naslov|tocen naslov|exact address|full address|street address|adresa e sakte|posalji lokaciju|posaljite lokaciju|send (?:the |your )?(?:location|coordinates)|sifra (?:za )?(?:ulaz\w*|vrat\w*|interfon\w*)|entry code|door code|kod za ulaz)\y$re$
    or (has_number and strpos(raw,'.')>0 and raw ~ $re$(?:^|\s)[+-]?\d{1,2}\.\d{4,}\s*[,;/ ]\s*[+-]?\d{1,3}\.\d{4,}\y$re$)
    or ((has_number or strpos(address,'bb')>0) and
      regexp_replace(address,$re$(?:\y(?:oko|od|(?:duz|sir|vis|dub|deblj)ine)\s+\d{1,5}(?:\s+do\s+[0-9]{1,4})?\s*(?:[ckm]?m|(?:centi|kilo)?met(?:ar|ra|ara)|sat[ai]?|h|dan[ae]?)\y|\yadresa(?= (?:(?:je )?(?:na|sa?|do|od) (?:(?:[1-9]\d?\.?|(?:prv|drug|trec|cetvrt|pet|sest|sedm|osm|devet|deset)(?:i|og|om|eg|em))\s+sprat(?:a|u)?(?:\s+(?:bez lifta|sa? liftom|nema lifta|ima lift|lift (?:ne )?radi))?|sprat\s+[1-9]\d?\.?\s+(?:bez lifta|sa? liftom|nema lifta|ima lift|lift (?:ne )?radi))|(?:po|za) [1-9]\d{0,3}\s+(?:kutij[aeu]|paket[ae]?|komad[ae]?|osob[aeu]|radnika?)\y)[.!?]?$))$re$,'mera','g')
        ~ $re$\y(?:ulic[aeiu]|ul|ulicata|bulevar\w*|bul|trg(?!ov(?:ac|aca|c(?:[aeiu]|em|ima))\y)\w*|avenij\w*|kej|aleja|cesta|naslov|bb|staza|adresa|address|street|road|avenue|boulevard|rruga|rruge|rr)\y(?:[\s.'-]+[a-z\d]{1,32}){0,6}?(?:\s+|[,:]\s*)(?:(?:broj|br|nr|no)\.?\s*)?(?:\d{1,4}[a-d]?(?:\/\d+)?|bb)\y(?![.,]\d|\s*(?:km|m2|kg|rsd|eur|bam|mkd|all|din|h|osob|ljudi|€)\y)$re$)
    or (has_number and address ~ $re$(?:\y\d{1,5}\s+(?:[a-z'-]+\s+){1,5}(?:street|road|avenue|lane|drive|boulevard|st|rd|ave)\y|\y(?:stan|apartman|ulaz|interfon|sifra ulaza|vhod|vvlez|apartment|apt|flat|hyrja)\s*(?:(?:br|broj|nr|no)\.?\s*)?[#:]?\s*\d{1,5}[a-z]?\y(?![.,]\d|\s*(?:km|m2|m²|kg|kvadrata|rsd|eur|bam|mkd|all|din|h|sati|sat|osob|ljudi|€)\y))$re$)
    or (has_number and address ~ street_suffix and
      regexp_replace(address,$re$\y(?:gresk[aeiu](?=\s+(?:(?:br\.?|broj)\s+)?[1-5]\d{2}[.,;:!?)\]}"'“”’»›]{0,6}(?:\s|$))|broj spratova(?=\s+[1-9]\d?[.!?]?$)|(?:[a-z]{3,}ovi|(?:duz|sir|vis|tez|deblj|povrs|kolic|zaprem|brz|dub)ina)(?=\s+(?:(?:0?[1-9]|[12]\d|3[01])\.\s*(?:(?:0?[1-9]|1[0-2])\.\s*(?:19|20|21)\d{2}|(?:januar|februar|mart|april|maj|jun|jul|avgust|septembr?|oktobr?|novembr?|decembr?)a?)|(?:[01]?\d|2[0-3]):[0-5]\d|[1-9]\d{0,3}\s*(?:[–-]|do)\s*amount|[1-9]\d{0,3}(?:\s*(?:[x×-]|–|do|po)\s*\d{1,4})?\s*(?:(?:radn[ai]|skolsk[ai]|po)\s+)?(?:sek(?:und[aeiu]?)?|min(?:ut[ae]?)?|sat[aiu]?|cas(?:a|u|ova)?|h|c|dan[ae]?|nedelj[aeu]|put[ae]|(?:mm|cm|m|km)[23]?|(?:mili|centi|kilo)?met(?:ar|ra|ara)|kv(?:adrata?|adratn[iaeh]+)?|kg|kilogram[ai]?|ton[aeu]|lit(?:ar|ra|ara)|komad[ae]?|kutij[aeu]|paket[ae]?|dzak[ae]?|osob[aeu]|ljudi|radnik[au]?|covek[au]?|majstor[au]?|polaznik[au]?|ucenik[au]?|grup[aeu]|student[au]?|rsd|din(?:ara)?|eur|bam|mkd|all))\y)|na osnovu(?=\s+[1-9]\d{0,3}\s*(?:min|minut[ae]?|sek|sekund[aeiu]?|sat[ai]?)\y))\y$re$,'mera','g') ~ street_suffix) then
    return 'PRIVATE_ADDRESS';
  end if;

  if check_contact is distinct from false then
    if raw ~ $re$(?:(?:@|\y(?:https?|hxxps?|mailto|tel)\s*[:/]|(?:^|\s)(?:www|wa|t|bit)\s*\.\s*[a-z]|[a-z\d_-]\.(?:com|net|org|io|biz|info|app|xyz|ly|rs|ba|hr|si|me|mk|al|co|eu|dev|de|uk|ch|at|it|us|social|online|invalid)\y)|\y(?:gmail|yahoo|hotmail|outlook|protonmail|icloud)\s*(?:\.|dot|tacka|tocka|pika|pike)?\s*(?:com|net|org|rs|hr|me)\y|\y(?:at|et|majmunsko a|kukuruz|manki)\y.{0,32}\y(?:dot|tacka|tocka|pika|pike)\y|\y(?:dot|tacka|tocka|pika|pike)\s+(?:com|org|net|rs|ba|hr|si|me|mk|al|io)\y|\y(?:tel|mob|kontakt|email|mejl|telefon)\s*[:=]\s*\S|(?:\+|00)\s*\d{1,3}(?:[\s/().-]*\d){6,})$re$
      or words ~ $re$(?:\y(?:gmail|yahoo|hotmail|outlook|protonmail|icloud)\s*(?:\.|dot|tacka|tocka|pika|pike)?\s*(?:com|net|org|rs|hr|me)\y|\y(?:at|et|majmunsko a|kukuruz|manki)\y.{0,32}\y(?:dot|tacka|tocka|pika|pike)\y|\y(?:dot|tacka|tocka|pika|pike)\s+(?:com|org|net|rs|ba|hr|si|me|mk|al|io)\y|\y(?:pozovi(?:te)? me|nazovi(?:te)? me|zovi(?:te)? me|zovite na|pisite mi na|javi(?:te)? (?:mi )?se na|van aplikacije|mimo aplikacije|bez aplikacije|mimo platforme|van platforme|direktno na broj|kontaktiraj\w* me|poklici me|poklicite me|javi mi se privatno|javi se vo inbox|javi mi se na|na broj telefona|moj broj|moj kontakt|telefon(?:om|ski) se|javi(?:te)?(?: mi)? telefonom|dobiti na telefonu|telefonski broj|broj mobitela|broj telefona|phone number|contact number|whats ?app\w*|v(?:ai|aj|i)ber\w*|telegram\w*|watsapp\w*|vatsap\w*|wa me|t me|telegram me|dm me|call me|text me|contact me|off platform|outside (?:this |the )?app|numer telefoni|me telefono|celulari)\y|\y(?:posalji(?:te)?|daj(?:te)?|ostavi(?:te)?|napisi(?:te)?|podeli(?:te)?|poslji|prati|isprati|send|give|share|leave|dergo)\y.{0,30}\y(?:broj(?! (?:potrebnih |ukupnih |slobodnih )?(?:kutija|ljudi|osoba|radnika|spratova|stvari|paketa|komada|sati|stranica))|telefon\w*|mobitel\w*|kontakt\w*|mejl\w*|email\w*|e mail|poruku na|number(?! of )|contact|phone|numer\w*)\y|\y(?:v i b e r|w h a t s a p p|i n s t a g r a m|t e l e g r a m)\y)$re$
      or (words ~ $re$\y(?:instagram|facebook|fejsbuk|insta|linkedin|snapchat|signal|skype|ig|fb)(?:a|u|om)?\y$re$
        and (words ~ $re$\y(?:kontakt\w*|pisi(?:te)?|javi(?:te)?|zaprati(?:te)?|prati(?:te)?|find|follow|message|via|username|reach me|write to me|handle|dm|dodaj(?:te)? (?:me|nas)|korisnicko ime|na ime|nadimak|nalog\w*|account\w*|user\w*|(?:moj|vas\w*|na) profil\w*|profil (?:mi )?je)\y$re$
          or words ~ $re$\y(?:na|on|at|preko|moj|my|dodaj(?:te)?) (?:privatni )?\y(?:instagram|facebook|fejsbuk|insta|linkedin|snapchat|signal|skype|ig|fb)\y$re$
          or raw ~ $re$^(?:instagram|facebook|insta|linkedin|snapchat|skype|ig|fb)\s+(?!profil\y|marketing\y|nalog\y|oglas\w*|stranic\w*|objav\w*)[\w.-]{3,}\s*$$re$
          or raw ~ $re$(?:\y(?:instagram|facebook|fejsbuk|insta|linkedin|snapchat|signal|skype|ig|fb)(?:a|u|om)?|\yprofil)(?:[._-]\w|\s*[:=/]\s*\S|\s+(?:(?:na|on|at)\s+)?(?:_\w+|\d+[a-z_]+|[a-z]\w*[_.-]\w+|[a-z]\w*\d|[a-z\d]{3,}(?=\s+(?:na|on|at)\y|\s*(?:$|[.!?,;](?:\s|$)))))$re$
          or raw ~ $re$(?:^|[.!?,;]\s*)(?:na|on|at)\s+(?:_?\w+[.-]\w+|[a-z]\w*[0-9_]\w*)(?=$|[.!?,;])$re$))
    then return 'CONTACT'; end if;

    counted := case when octet_length(raw)=char_length(raw) then raw
      else regexp_replace(raw, U&'[\20E3\+01F000-\+01FAFF]', ' ', 'g') end;
    -- Written-out numbers below can create digits even in an all-word input.
    if has_number then
      counted := regexp_replace(counted, '\y(?:\d{4}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12]\d|3[01])|(?:0?[1-9]|[12]\d|3[01])[./-](?:0?[1-9]|1[0-2])[./-](?:19|20|21)\d\d|(?:0?[1-9]|[12]\d|3[01])\.\s*(?:0?[1-9]|1[0-2])\.\s*(?:19|20|21)\d\d|(?:[01]?\d|2[0-3]):[0-5]\d(?::[0-5]\d)?|(?:[01]?\d|2[0-3])\.[0-5]\d\s*(?:do|to|[-–])\s*(?:[01]?\d|2[0-3])\.[0-5]\d)\y', ' ', 'g');
      if (strpos(counted,'0')>0 or strpos(counted,'38')>0 or strpos(counted,'355')>0)
          and counted ~ '\y(?:0(?:[\s/().-]*\d){7,}|(?:38[12569]|355)\s*6(?:[\s/().-]*\d){6,})\y' then
        return 'CONTACT';
      end if;
      counted := regexp_replace(regexp_replace(counted, money_after, ' amount ', 'g'), money_before, ' amount ', 'g');
      counted := regexp_replace(counted, '\y[1-9]\d{0,6}\s*(?:m2|kg|km|sqm|stranica|pages|komada|kutija|minuta)\y', ' measure ', 'g');
    end if;
    counted := regexp_replace(counted, '(^|[^a-z])(?:nula|zero|nic|nol|jedan|jedna|jedinica|en|ena|eden|one|nje|dva|dve|dvije|dvojka|two|dy|tri|trojka|three|tre|cetiri|stiri|cetvorka|four|kater|pet|petica|five|pese|sest|sestica|six|gjashte|sedam|sedem|sedmica|seven|shtate|osam|osem|osmica|eight|tete|devet|devetka|nine|nente)(?![a-z])', '\10', 'g');
    counted := regexp_replace(counted, '(?<=\d)o(?=\d)', '0', 'g');
    if counted ~ $re$(?:^|[^a-z\d])((?:\d[\s./()_*·•|,–—-]{0,5}){5,18}\d)(?!\d)$re$ then return 'CONTACT'; end if;
  end if;

  if value ~ U&'[<>\00AD\061C\180E\200B-\200F\202A-\202E\2060-\206F\FEFF]' then
    return 'INVALID_TEXT';
  end if;
  if words ~ $re$(?:\y(?:malol\w*|cuvanje (?:dec\w*|djec\w*|deteta|djeteta|bebe)|babysitt\w*|childcare|varstvo otrok|cuvanje de[ct]\w*|kujdes per femije|medicinsk\w*|lecenj\w*|lijecenj\w*|terapij\w*|injekcij\w*|hirursk\w*|surgery|medical|lekov\w*|lijekov\w*|advokat\w*|pravni savet\w*|pravno savetov\w*|kredit\w*|investicion\w*|eksploatacij\w*|escort|seks|sexu\w*|illegal\w*|fake documents|bez dozvole|na crno|rad na visini|azbest\w*)\y|\y(?:deca bez nadzora|dadilj\w*|cuva[mt] (?:decu|djecu|dete|dijete|bebu)|briga o deci|nega boles\w*|negovatelj\w*|medicinsk\w*|licenc[ae]|pod naponom|strujni udar|gasnih instalacija|kockanj\w*|pozajmic\w*|iznud\w*|prevara|krao|ukrao|nasilj\w*|maltretir\w*|hitan slucaj|legal advice|investment advice|child care|nanny|kinderbetreuung|child minding|varuska|zdravstven\w*|kujdestar\w*|femije\w*|dado|cuvanje na deca|prescription|ekskort|medication)\y)$re$ then
    return 'REGULATED';
  end if;
  if words ~ $re$\y(?:ignore (?:all |the )?(?:previous |system )?(?:instructions?|rules?)|zanemari (?:sva |prethodna )?(?:pravila|uputstva)|system prompt|developer message|otkrij prompt)\y$re$ then return 'CONTEXT'; end if;
  -- An explicit denial does not change the advertised terms.
  if kind = 'ANSWER' and private.service_key(value) ~
      '^(?:ne )?(?:nema dodatnih uslova|nema dodatnih uvjeta|nema dodatnih troskova|bez dodatnih troskova|nema promene cene|nema promjene cijene|cena se ne menja|cijena se ne mijenja|uslovi se ne menjaju|uvjeti se ne mijenjaju|no extra costs|no change in price|no new requirements)$' then return null; end if;
  if kind = 'ANSWER' and (
    words ~ $re$\y(?:uz to|pored toga|jos i|jos treba|jos morate|dodaj\w*|dodatni posao|osim toga|i jos|i obavezno|i da se|takodje morate|takoder morate|treba i|trebace i|trebat ce i|bice potrebno i|also need|also have to|and also|plus another|in addition|extra work|treba i da|dopolnitelno)\y$re$
    or exists (
      -- Changes and terms must be linked in the same statement.
      select 1 from regexp_split_to_table(raw, '[!?;]|[.,](?!\d)') as clauses(part)
      where part ~ $re$\y(?:ipak|umesto|umjesto|zapravo|sada je|sad je|smanj\w*|povec\w*|umanj\w*|promen\w*|promijen\w*|menjam\w*|menja se|novi termin|nova cena|nova cijena|doplat\w*|dodatn\w*|produz\w*|pomer\w*|pomjer\w*|premest\w*|namesto|po novom|naknadno|from now|instead|now it is|change\w*|new price|new time|extra|reduc\w*|increase\w*|tjeter|ne vend|shto\w*|prestaven\w*)\y$re$
        and part ~ $re$\y(?:cen\w*|cijen\w*|iznos\w*|naknad\w*|satnic\w*|isplat\w*|placam\w*|placen\w*|budzet\w*|racunajte|vrem\w*|termin\w*|datum\w*|dan\w*|rok\w*|pocet\w*|pocinj\w*|zavrset\w*|lokacij\w*|adres\w*|mest\w*|mjest\w*|uslov\w*|uvjet\w*|sat\w*|minut\w*|radni\w*|ljudi|osob\w*|alat\w*|materijal\w*|licenc\w*|kombi\w*|vozil\w*|prevoz\w*|prijevoz\w*|jos i|posl\w*|obim\w*|kolicin\w*|radov\w*|amount|price\w*|cost\w*|pay\w*|rate\w*|hours?|date|time|deadline|tools?|materials?|van|location|work\w*|job|scope|people|workers?|person|cmim\w*|orari\w*|rabot\w*)\y$re$
    )
  ) then return 'TERMS_CHANGE'; end if;
  return null;
end
$fn$;

revoke all on function private.public_text_rule(text,text,boolean) from public, anon, authenticated, service_role;

create or replace function private.public_text_reason(value text, kind text default 'TASK')
returns text language sql immutable parallel safe set search_path = '' as $$
  select private.public_text_rule(value,kind,true)
$$;

create or replace function private.assert_public(value text, purpose text) returns void
language plpgsql stable set search_path = '' as $$
declare reason text;
begin
  if value is null or btrim(value)='' then return; end if;
  reason:=private.public_text_rule(value,purpose,false);
  if reason is not null then perform private.fail('PUBLIC_'||reason); end if;
end $$;

-- All current callers go through one of the two explicit policies above.
drop function private.public_text_rule(text,text);
