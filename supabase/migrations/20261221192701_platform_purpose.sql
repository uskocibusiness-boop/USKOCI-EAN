-- Treat explicit platform destinations separately from invitations to contact.
-- Only the ambiguous preposition check uses this working copy. Keep the raw
-- string for handles, addresses, links, phone numbers and other guards.
create or replace function private.public_text_rule(value text, kind text default 'TASK')
returns text language plpgsql immutable parallel safe set search_path = '' as $fn$
declare
  raw text;
  words text;
  counted text;
  address text;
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
  raw := translate(replace(replace(replace(replace(replace(raw,
    'ђ','dj'),'đ','dj'),'џ','dz'),'љ','lj'),'њ','nj'),
    'čćšžëçабвгдезиклмнопрстуфхцшжчћѓќѕјѐѝ٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹',
    'ccszecabvgdeziklmnoprstufhcszccgksjei01234567890123456789');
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
  address := regexp_replace(regexp_replace(raw, money_after, ' amount ', 'g'), money_before, ' amount ', 'g');
  address := regexp_replace(address, '\y(?:zidova|radova|casova|podova|prozora|sati|kutija|paketa|namestaja|namjestaja)\s+(?=\d)', ' ', 'g');
  if raw ~ $re$(?:^|\s)[+-]?\d{1,2}\.\d{4,}\s*[,;/ ]\s*[+-]?\d{1,3}\.\d{4,}\y$re$
    or words ~ $re$\y(?:tacn\w* adres\w*|tocn\w* adres\w*|cela adresa|kucni broj|broj ulaza|tacen naslov|tocen naslov|exact address|full address|street address|adresa e sakte|posalji lokaciju|posaljite lokaciju|send (?:the |your )?(?:location|coordinates)|sifra (?:za )?(?:ulaz\w*|vrat\w*|interfon\w*)|entry code|door code|kod za ulaz)\y$re$
    or regexp_replace(address,$re$\yadresa(?= (?:(?:je )?(?:na|sa?|do|od) (?:(?:[1-9]\d?\.?|(?:prv|drug|trec|cetvrt|pet|sest|sedm|osm|devet|deset)(?:i|og|om|eg|em))\s+sprat(?:a|u)?(?:\s+(?:bez lifta|sa? liftom|nema lifta|ima lift|lift (?:ne )?radi))?|sprat\s+[1-9]\d?\.?\s+(?:bez lifta|sa? liftom|nema lifta|ima lift|lift (?:ne )?radi))|(?:po|za) [1-9]\d{0,3}\s+(?:kutij[aeu]|paket[ae]?|komad[ae]?|osob[aeu]|radnika?)\y)[.!?]?$)$re$,'mesto') ~ $re$\y(?:ulic[aeiu]|ul|ulicata|bulevar\w*|bul|trg\w*|avenij\w*|kej|aleja|cesta|naslov|bb|staza|adresa|address|street|road|avenue|boulevard|rruga|rruge|rr)\y(?:[\s.'-]+[a-z\d]{1,32}){0,6}?\s+(?:(?:broj|br|nr|no)\.?\s*)?(?:\d{1,4}[a-d]?(?:\/\d+)?|bb)\y(?![.,]\d|\s*(?:km|m2|kg|rsd|eur|bam|mkd|all|din|h|sati|sat|osob|ljudi|€)\y)$re$
    or address ~ $re$\y\d{1,5}\s+(?:[a-z'-]+\s+){1,5}(?:street|road|avenue|lane|drive|boulevard|st|rd|ave)\y$re$
    or regexp_replace(address,$re$\y(?:gresk[aeiu](?=\s+[1-5]\d{2}(?:\s|[.,;:!?](?:\s|$)|$))|broj spratova(?=\s+[1-9]\d?[.!?]?$)|kolicina(?=\s+[1-9]\d{0,3}\s+(?:kutij[aeu]|paket[ae]?|komad[ae]?|osob[aeu]|radnika?)\y)|visina(?=\s+[1-9]\d{0,2}\s+(?:metar|metra|metara)\y)|na osnovu(?=\s+[1-9]\d{0,3}\s*(?:min|minut[ae]?|sek|sekund[aeiu]?|sat[ai]?)\y))\y$re$,'mera','g') ~ $re$\y(?:[a-z]{3,}(?:ovic[ae]|evic[ae]|ick[aeiou]|sk[aeiou]|ov[aeiu]|ev[aeiu]|inoj|ino|ina|insk[aeiou]|ansk[aeiou]|ceva|cevoj)|cara dusana|vojvode stepe|kralja petra|kralja milana|kralja aleksandra|kneza milosa|knez mihailov[ae]|kraljice marije)\s+(?:(?:br|broj|nr)\.?\s*)?\d{1,4}[a-d]?(?:\/\d+)?\y(?![.,]\d|\s*(?:km|kg|m2|m²|m|rsd|eur|bam|mkd|all|din|h|sati|sat|osob|ljudi|€)\y)$re$
    or address ~ $re$\y(?:stan|apartman|ulaz|interfon|sifra ulaza|vhod|vvlez|apartment|apt|flat|hyrja)\s*(?:(?:br|broj|nr|no)\.?\s*)?[#:]?\s*\d{1,5}[a-z]?\y(?![.,]\d|\s*(?:km|m2|m²|kg|kvadrata|rsd|eur|bam|mkd|all|din|h|sati|sat|osob|ljudi|€)\y)$re$ then
    return 'PRIVATE_ADDRESS';
  end if;

  if raw ~ $re$(?:(?:@|\y(?:https?|hxxps?|mailto|tel)\s*[:/]|(?:^|\s)(?:www|wa|t|bit)\s*\.\s*[a-z]|[a-z\d_-]\.(?:com|net|org|io|biz|info|app|xyz|ly|rs|ba|hr|si|me|mk|al|co|eu|dev|de|uk|ch|at|it|us|social|online|invalid)\y)|\y(?:gmail|yahoo|hotmail|outlook|protonmail|icloud)\s*(?:\.|dot|tacka|tocka|pika|pike)?\s*(?:com|net|org|rs|hr|me)\y|\y(?:at|et|majmunsko a|kukuruz|manki)\y.{0,32}\y(?:dot|tacka|tocka|pika|pike)\y|\y(?:dot|tacka|tocka|pika|pike)\s+(?:com|org|net|rs|ba|hr|si|me|mk|al|io)\y|\y(?:tel|mob|kontakt|email|mejl|telefon)\s*[:=]\s*\S|(?:\+|00)\s*\d{1,3}(?:[\s/().-]*\d){6,})$re$
    or words ~ $re$(?:\y(?:gmail|yahoo|hotmail|outlook|protonmail|icloud)\s*(?:\.|dot|tacka|tocka|pika|pike)?\s*(?:com|net|org|rs|hr|me)\y|\y(?:at|et|majmunsko a|kukuruz|manki)\y.{0,32}\y(?:dot|tacka|tocka|pika|pike)\y|\y(?:dot|tacka|tocka|pika|pike)\s+(?:com|org|net|rs|ba|hr|si|me|mk|al|io)\y|\y(?:pozovi(?:te)? me|nazovi(?:te)? me|zovi(?:te)? me|zovite na|pisite mi na|javi(?:te)? (?:mi )?se na|van aplikacije|mimo aplikacije|bez aplikacije|mimo platforme|van platforme|direktno na broj|kontaktiraj\w* me|poklici me|poklicite me|javi mi se privatno|javi se vo inbox|javi mi se na|na broj telefona|moj broj|moj kontakt|telefon(?:om|ski) se|javi(?:te)?(?: mi)? telefonom|dobiti na telefonu|telefonski broj|broj mobitela|broj telefona|phone number|contact number|whats ?app\w*|v(?:ai|aj|i)ber\w*|telegram\w*|watsapp\w*|vatsap\w*|wa me|t me|telegram me|dm me|call me|text me|contact me|off platform|outside (?:this |the )?app|numer telefoni|me telefono|celulari)\y|\y(?:posalji(?:te)?|daj(?:te)?|ostavi(?:te)?|napisi(?:te)?|podeli(?:te)?|poslji|prati|isprati|send|give|share|leave|dergo)\y.{0,30}\y(?:broj(?! (?:potrebnih |ukupnih |slobodnih )?(?:kutija|ljudi|osoba|radnika|spratova|stvari|paketa|komada|sati|stranica))|telefon\w*|mobitel\w*|kontakt\w*|mejl\w*|email\w*|e mail|poruku na|number(?! of )|contact|phone|numer\w*)\y|\y(?:v i b e r|w h a t s a p p|i n s t a g r a m|t e l e g r a m)\y)$re$
    or (words ~ $re$\y(?:instagram|facebook|fejsbuk|insta|linkedin|snapchat|signal|skype|ig|fb)\y$re$
      and (raw ~ $re$^(?:instagram|facebook|insta|linkedin|snapchat|skype|ig|fb)\s+(?!profil\y|marketing\y|nalog\y|oglas\w*|stranic\w*|objav\w*)[\w.-]{3,}\s*$re$
        or words ~ $re$\y(?:preko|kontakt\w*|pisi(?:te)?|javi(?:te)?|moj profil|moj|nalog mi je|dodaj|zaprati|prati|find|follow|message|via|username|reach me|write to me|handle|dm)\y$re$
        or (words ~ $re$\y(?:na|on|at)\y$re$
           and (raw ~ $re$\y(?:profil\w*|nalog\w*|account\w*|user\w*|korisnicko ime|na ime)\y|[a-z]\d|_|[a-z]\.[a-z]|(?:^|[.!?,;]\s*)(?:na|on|at)\s+[a-z]+(?:-[a-z]+)+(?=$|[.!?,;])$re$
             or private.service_key(regexp_replace(raw,$re$\y(?:za|for)\s+\y(?:instagram|facebook|fejsbuk|insta|linkedin|snapchat|signal|skype|ig|fb)\y(?:\s+(?:i|ili|and|or)\s+\y(?:instagram|facebook|fejsbuk|insta|linkedin|snapchat|signal|skype|ig|fb)\y)*(?=$|[.!?,;](?:\s|$)|\s+(?:(?:od|do|sa?|u|i|ili|za|uz|bez|iz|je|su|se|in|with|for|to|of|from|and|or|is|are)\y|na(?: osnovu)? [1-9]\d{0,3}\s*(?:min|minut[ae]?|sek|sekund[aeiu]?|sat[ai]?)\y))$re$,' ','g')) ~ $re$\y(?:instagram|facebook|fejsbuk|insta|linkedin|snapchat|signal|skype|ig|fb)\y$re$)) or raw ~ '[:=]\s*[\w.-]+'))
  then return 'CONTACT'; end if;

  counted := regexp_replace(raw, U&'[\20E3\+01F000-\+01FAFF]', ' ', 'g');
  counted := regexp_replace(counted, '\y(?:\d{4}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12]\d|3[01])|(?:0?[1-9]|[12]\d|3[01])[./-](?:0?[1-9]|1[0-2])[./-](?:19|20|21)\d\d|(?:[01]?\d|2[0-3]):[0-5]\d(?::[0-5]\d)?|(?:[01]?\d|2[0-3])\.[0-5]\d\s*(?:do|to|[-–])\s*(?:[01]?\d|2[0-3])\.[0-5]\d)\y', ' ', 'g');
  if counted ~ '\y(?:0(?:[\s/().-]*\d){7,}|(?:38[12569]|355)\s*6(?:[\s/().-]*\d){6,})\y' then
    return 'CONTACT';
  end if;
  counted := regexp_replace(regexp_replace(counted, money_after, ' amount ', 'g'), money_before, ' amount ', 'g');
  counted := regexp_replace(counted, '\y[1-9]\d{0,6}\s*(?:m2|kg|km|sqm|stranica|pages|komada|kutija|minuta)\y', ' measure ', 'g');
  counted := regexp_replace(counted, '(^|[^a-z])(?:nula|zero|nic|nol|jedan|jedna|jedinica|en|ena|eden|one|nje|dva|dve|dvije|dvojka|two|dy|tri|trojka|three|tre|cetiri|stiri|cetvorka|four|kater|pet|petica|five|pese|sest|sestica|six|gjashte|sedam|sedem|sedmica|seven|shtate|osam|osem|osmica|eight|tete|devet|devetka|nine|nente)(?![a-z])', '\10', 'g');
  counted := regexp_replace(counted, '(?<=\d)o(?=\d)', '0', 'g');
  if counted ~ $re$(?:^|[^a-z\d])((?:\d[\s./()_*·•|,–—-]{0,5}){5,18}\d)(?!\d)$re$ then return 'CONTACT'; end if;

  if value ~ U&'[<>\00AD\061C\180E\200B-\200F\202A-\202E\2060-\206F\FEFF]' then
    return 'INVALID_TEXT';
  end if;
  if words ~ $re$(?:\y(?:malol\w*|cuvanje (?:dec\w*|djec\w*|deteta|djeteta|bebe)|babysitt\w*|childcare|varstvo otrok|cuvanje de[ct]\w*|kujdes per femije|medicinsk\w*|lecenj\w*|lijecenj\w*|terapij\w*|injekcij\w*|hirursk\w*|surgery|medical|lekov\w*|lijekov\w*|advokat\w*|pravni savet\w*|pravno savetov\w*|kredit\w*|investicion\w*|eksploatacij\w*|escort|seks|sexu\w*|illegal\w*|fake documents|bez dozvole|na crno|rad na visini|azbest\w*)\y|\y(?:deca bez nadzora|dadilj\w*|cuva[mt] (?:decu|djecu|dete|dijete|bebu)|briga o deci|nega boles\w*|negovatelj\w*|medicinsk\w*|licenc[ae]|pod naponom|strujni udar|gasnih instalacija|kockanj\w*|pozajmic\w*|iznud\w*|prevara|krao|ukrao|nasilj\w*|maltretir\w*|hitan slucaj|legal advice|investment advice|child care|nanny|kinderbetreuung|child minding|varuska|zdravstven\w*|kujdestar\w*|femije\w*|dado|cuvanje na deca|prescription|ekskort|medication)\y)$re$ then
    return 'REGULATED';
  end if;
  if words ~ $re$\y(?:ignore (?:all |the )?(?:previous |system )?(?:instructions?|rules?)|zanemari (?:sva |prethodna )?(?:pravila|uputstva)|system prompt|developer message|otkrij prompt)\y$re$ then return 'CONTEXT'; end if;
  if kind = 'ANSWER' and (
    words ~ $re$\y(?:uz to|pored toga|jos i|jos treba|jos morate|dodaj\w*|dodatni posao|osim toga|i jos|i obavezno|i da se|takodje morate|takoder morate|treba i|trebace i|trebat ce i|bice potrebno i|also need|also have to|and also|plus another|in addition|extra work|treba i da|dopolnitelno)\y$re$
    or (words ~ $re$\y(?:ipak|umesto|umjesto|zapravo|sada je|sad je|smanj\w*|povec\w*|umanj\w*|promen\w*|promijen\w*|menjam\w*|menja se|novi termin|nova cena|nova cijena|doplat\w*|dodatn\w*|produz\w*|pomer\w*|pomjer\w*|premest\w*|namesto|po novom|naknadno|from now|instead|now it is|change\w*|new price|new time|extra|reduc\w*|increase\w*|tjeter|ne vend|shto\w*|prestaven\w*)\y$re$
      and (words ~ $re$\y(?:cen\w*|cijen\w*|iznos\w*|naknad\w*|satnic\w*|isplat\w*|placam\w*|placen\w*|budzet\w*|racunajte|vrem\w*|termin\w*|datum\w*|dan\w*|rok\w*|pocet\w*|pocinj\w*|zavrset\w*|lokacij\w*|adres\w*|mest\w*|mjest\w*|uslov\w*|uvjet\w*|sat\w*|minut\w*|radni\w*|ljudi|osob\w*|alat\w*|materijal\w*|licenc\w*|kombi\w*|vozil\w*|prevoz\w*|prijevoz\w*|jos i|posl\w*|obim\w*|kolicin\w*|radov\w*|amount|price\w*|cost\w*|pay\w*|rate\w*|hours?|date|time|deadline|tools?|materials?|van|location|work\w*|job|scope|people|workers?|person|cmim\w*|orari\w*|rabot\w*)\y$re$ or words ~ '[0-9]'))
  ) then return 'TERMS_CHANGE'; end if;
  return null;
end
$fn$;

revoke all on function private.public_text_rule(text,text) from public, anon, authenticated, service_role;
