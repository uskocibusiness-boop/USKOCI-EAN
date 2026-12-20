-- Private, append-only service tree. The consumer supplies no IDs for new rows.
-- A shared namespace prevents an alias from becoming another service.
create function private.service_key(value text)
returns text language sql immutable strict parallel safe set search_path = '' as $$
  select btrim(regexp_replace(translate(
    replace(replace(replace(replace(replace(
      lower(translate(normalize(value, NFC),
        'ČĆŠŽĐËÇАБВГДЕЗИКЛМНОПРСТУФХЦШЖЧЋЃЌЅЈЀЍЂЏЉЊ',
        'čćšžđëçабвгдезиклмнопрстуфхцшжчћѓќѕјѐѝђџљњ')),
      'ђ','dj'),'đ','dj'),'џ','dz'),'љ','lj'),'њ','nj'),
    'čćšžëçабвгдезиклмнопрстуфхцшжчћѓќѕјѐѝ',
    'ccszecabvgdeziklmnoprstufhcszccgksjei'),
    '[^a-z0-9]+', ' ', 'g'))
$$;

create table private.services (
  id uuid primary key default gen_random_uuid(),
  parent_id uuid references private.services(id) on delete restrict,
  kind text not null check (kind in ('ROOT','GROUP','SERVICE')),
  label text not null check (label = btrim(label) and char_length(label) between 2 and 96),
  modes text[] not null,
  source text not null default 'DISCOVERED' check (source in ('SYSTEM','DISCOVERED')),
  exchange boolean not null default false,
  created_at timestamptz not null default now(),
  check ((kind = 'ROOT') = (parent_id is null) and parent_id is distinct from id),
  check ((kind <> 'SERVICE' and modes = '{}' and not exchange)
    or (kind = 'SERVICE' and modes in ('{ON_SITE}','{REMOTE}','{ON_SITE,REMOTE}')))
);
create unique index services_one_root on private.services(kind) where kind = 'ROOT';
create index services_parent_id on private.services(parent_id);

create table private.service_names (
  name text not null,
  name_key text generated always as (private.service_key(name)) stored primary key,
  service_id uuid not null references private.services(id) on delete restrict,
  canonical boolean not null default false,
  check (name_key <> '' and char_length(name) <= 96)
);
create unique index services_one_name on private.service_names(service_id) where canonical;
create index service_names_service_id on private.service_names(service_id);

-- Build once on catalogue changes, never scan the whole tree in an interview turn.
create table private.catalog_state (
  singleton boolean primary key default true check (singleton),
  version bigint not null default 0,
  snapshot jsonb not null default '{}'
);
alter table private.services enable row level security;
alter table private.service_names enable row level security;
alter table private.catalog_state enable row level security;
revoke all on private.services, private.service_names, private.catalog_state from public, anon, authenticated;

-- Original catalogue V2 IDs, parent IDs, mode (O, R, B), canonical labels and synonym list.
-- * is the root. G marks grouping nodes, which may never be offered as a service.
do $bootstrap$
declare
  rows jsonb := $seed$[
  [1,0,"*","USKOČI"],
  [2,1,"G","Dom, gradnja i popravke"],
  [3,2,"G","Završni građevinski radovi"],
  [4,3,"O","Molerski radovi",["molerske radove","molerskih radova","moleraj","soboslikarski radovi","slikopleskarska dela","painting and decorating"]],
  [5,4,"O","Krečenje zidova",["krečenje","krečenja","krečim","okrečiti","okrečim","okreči","krečenje stana","krečenje sobe","farbanje zidova","bojenje zidova","ličenje zidova","bojanje zidova","pleskanje sten","beljenje sten","бојадисување ѕидови","варосување","lyerje muresh","lyerjen e mureve","wall painting","paint the walls","painting walls","painting the walls","interior painting"]],
  [6,4,"O","Gletovanje zidova",["gletovanje","gletanje","gletujem","skim coating"]],
  [7,4,"O","Postavljanje tapeta",["lepljenje tapeta","lijepljenje tapeta","wallpaper installation"]],
  [8,4,"O","Dekorativno krečenje",["dekorativno farbanje"]],
  [9,3,"O","Gipsarski radovi",["gipsane radove","suhomontaža","drywall work"]],
  [10,9,"O","Montaža gipsanih ploča",["montaža knaufa","postavljanje gipsanih ploča","drywall installation"]],
  [11,9,"O","Izrada pregradnih zidova od gipsa"],
  [12,9,"O","Izrada spuštenih plafona od gipsa"],
  [13,3,"O","Keramičarski radovi",["keramičarske radove","postavljanje pločica","postavljanje keramike","polaganje ploščic","поставување плочки","tile installation","tiling"]],
  [14,13,"O","Postavljanje zidnih pločica"],
  [15,13,"O","Postavljanje podnih pločica"],
  [16,13,"O","Fugovanje pločica"],
  [17,3,"O","Malterisanje"],
  [18,3,"O","Fasaderski radovi"],
  [19,3,"O","Hidroizolacija"],
  [20,3,"O","Termoizolacija"],
  [21,2,"G","Zidanje i konstrukcije"],
  [22,21,"O","Zidarski radovi"],
  [23,21,"O","Betonski radovi"],
  [24,21,"O","Tesarski radovi"],
  [25,21,"O","Rušenje nenosećih pregrada"],
  [26,21,"O","Izrada i popravka ograda"],
  [27,2,"G","Instalacije"],
  [28,27,"O","Vodoinstalaterski radovi",["vodoinstalaterske radove","vodoinstalaterske usluge","plumbing"]],
  [29,28,"O","Popravka slavina",["popravka slavine","popravku slavine","popravka česme","popravku česme","zamena slavine","faucet repair","tap repair"]],
  [30,28,"O","Montaža sanitarija"],
  [31,28,"O","Otpušavanje odvoda",["otpušavanje sudopere","čišćenje odvoda","unclogging drains"]],
  [32,28,"O","Popravka curenja vode",["curenje vode","curi voda","curi cev","pipe leak repair"]],
  [33,27,"O","Elektroinstalaterski radovi",["elektroinstalaterske radove","elektroinstalacije","electrical work"]],
  [34,33,"O","Zamena utičnica i prekidača"],
  [35,33,"O","Montaža rasvete",["postavljanje rasvete","montaža lustera","lighting installation"]],
  [36,33,"O","Popravka električnih instalacija"],
  [37,27,"O","Radovi na grejanju"],
  [38,27,"O","Radovi na klima-uređajima",["servis klime","servis klima uređaja","air conditioning service"]],
  [39,38,"O","Čišćenje klima-uređaja",["čišćenje klime","pranje klime","ac cleaning"]],
  [40,38,"O","Montaža klima-uređaja",["montaža klime","ugradnja klime","ugradnju klime","ac installation"]],
  [41,27,"O","Ventilacioni radovi"],
  [42,2,"G","Podovi, vrata i prozori"],
  [43,42,"O","Parketarski radovi"],
  [44,43,"O","Postavljanje parketa"],
  [45,43,"O","Brušenje i lakiranje parketa"],
  [46,42,"O","Postavljanje laminata",["postavljanje laminatnog poda","laminate flooring installation"]],
  [47,42,"O","Postavljanje vinilnih podova"],
  [48,42,"O","Postavljanje tepiha"],
  [49,42,"O","Montaža unutrašnjih vrata"],
  [50,42,"O","Popravka vrata"],
  [51,42,"O","Montaža prozora"],
  [52,42,"O","Popravka prozora"],
  [53,42,"O","Servis roletni"],
  [54,42,"O","Montaža komarnika",["montaža mrežica za komarce"]],
  [55,2,"G","Krov i spoljašnji radovi"],
  [56,55,"O","Krovopokrivački radovi",["krovopokrivačke radove","roofing"]],
  [57,55,"O","Limarski radovi na krovu"],
  [58,55,"O","Popravka oluka"],
  [59,55,"O","Čišćenje oluka"],
  [60,126,"O","Popločavanje dvorišta"],
  [61,2,"G","Nameštaj i montaža"],
  [62,61,"O","Sastavljanje nameštaja",["montaža nameštaja","montažu nameštaja","sastavljanje namještaja","montaža namještaja","sklapanje nameštaja","sklapanje namještaja","sastavljanje ormara","montaža ormara","sastavljam nameštaj","montiram nameštaj","montaža pohištva","составување мебел","монтажа на мебел","montim mobiljesh","furniture assembly","assemble furniture"]],
  [67,61,"O","Rastavljanje nameštaja",["demontaža nameštaja","demontaža namještaja","furniture disassembly"]],
  [68,61,"O","Montaža polica",["montiranje polica","postavljanje polica","shelf installation"]],
  [69,61,"O","Montaža televizora na zid",["montaža televizora","tv mounting"]],
  [70,61,"O","Montaža garnišni"],
  [71,61,"O","Kačenje slika i ogledala"],
  [72,61,"O","Popravka nameštaja"],
  [73,61,"O","Stolarski radovi",["stolarske radove","carpentry"]],
  [74,61,"O","Tapaciranje nameštaja"],
  [75,2,"G","Tehničko planiranje"],
  [76,75,"B","Arhitektonsko projektovanje"],
  [77,75,"B","Dizajn enterijera",["dizajn interijera","interior design"]],
  [78,75,"B","Tehničko crtanje"],
  [79,75,"B","Izrada predmera radova"],
  [80,1,"G","Čišćenje i održavanje"],
  [81,80,"O","Čišćenje stambenog prostora",["čistim stanove","čistim stan","čišćenje stana","čišćenje stanova","čišćenje kuće","čišćenje kuća","čišćenje apartmana","čišćenje doma","spremanje stana","spremanje kuće","pospremanje stana","sređivanje stana","čiščenje stanovanja","čiščenje stanovanj","čiščenje hiše","чистење стан","чистење станови","чистење на стан","pastrim banese","pastrim apartamenti","pastrim shtëpie","pastrimin e banesës","house cleaning","home cleaning","cleaning my apartment","apartment cleaning","clean my apartment","clean my house","clean apartments"]],
  [85,80,"O","Čišćenje nakon renoviranja",["čišćenje posle radova","čišćenje nakon radova","post construction cleaning"]],
  [86,80,"O","Čišćenje poslovnog prostora",["čišćenje kancelarije","čišćenje kancelarija","čišćenje ureda","office cleaning"]],
  [87,80,"O","Čišćenje zajedničkih prostorija zgrade"],
  [88,80,"O","Pranje prozora",["pranje stakala","perem prozore","čišćenje prozora","window cleaning"]],
  [89,80,"O","Dubinsko čišćenje nameštaja i dušeka",["dubinsko pranje nameštaja","dubinsko čišćenje nameštaja","dubinsko pranje namještaja","upholstery cleaning"]],
  [92,80,"O","Pranje tepiha",["pranje ćilima","carpet cleaning"]],
  [93,80,"O","Pranje i peglanje veša"],
  [94,80,"O","Pranje pod pritiskom"],
  [95,80,"O","Organizovanje prostora"],
  [96,80,"O","Čišćenje podruma i tavana"],
  [97,126,"O","Čišćenje snega",["uklanjanje snega","čišćenje snijega","snow removal"]],
  [98,126,"O","Održavanje bazena"],
  [99,80,"O","Dezinsekcija"],
  [100,80,"O","Deratizacija"],
  [101,1,"G","Selidbe, prevoz i fizička pomoć"],
  [102,101,"G","Fizička pomoć"],
  [103,102,"O","Pomoć pri nošenju stvari",["nošenje stvari","pomoć pri selidbi","pomoć oko selidbe","pomoć pri nošenju","nošenje nameštaja","nošenje namještaja","moving help","carry furniture"]],
  [104,102,"O","Utovar i istovar",["utovar","istovar","loading and unloading"]],
  [105,102,"O","Pakovanje stvari za selidbu"],
  [106,102,"O","Raspakivanje stvari"],
  [108,102,"O","Pomoć pri raščišćavanju prostora"],
  [110,101,"G","Prevoz i selidbe"],
  [111,110,"O","Organizovana selidba",["selidba","selidbu","selidbe","preseljenje","selitev","преселба","zhvendosje banese","house move","moving services"]],
  [112,110,"O","Prevoz nameštaja",["prevoz namještaja","prijevoz namještaja","transport nameštaja","prevoz ormara","prevoz kauča","prevoz pohištva","превоз на мебел","transport mobiljesh","furniture transport","furniture delivery"]],
  [113,110,"O","Prevoz kućnih aparata",["prevoz bele tehnike","prevoz frižidera","prevoz veš mašine","appliance transport"]],
  [114,110,"O","Prevoz robe",["prijevoz robe","transport robe","freight transport"]],
  [115,110,"O","Odvoz kabastih stvari",["odvoz starog nameštaja","odvoz kabastog otpada","junk removal"]],
  [116,110,"O","Odvoz građevinskog otpada",["odvoz šuta","odvoz šute"]],
  [117,101,"G","Dostava i svakodnevne obaveze"],
  [118,117,"O","Dostava paketa i dokumenata",["dostava paketa","dostavu paketa","dostava dokumenata","dostava pošiljki","kurirske usluge","package delivery","parcel delivery"]],
  [120,117,"O","Dostava namirnica",["dostavu namirnica","grocery delivery"]],
  [121,117,"O","Dostava hrane",["dostavu hrane","food delivery"]],
  [122,117,"O","Kupovina po spisku"],
  [123,117,"O","Preuzimanje i vraćanje stvari"],
  [124,117,"O","Čekanje u redu"],
  [125,117,"O","Pomoć pri odlasku u ustanovu"],
  [126,1,"G","Dvorište, bašta i poljoprivreda"],
  [127,126,"O","Održavanje travnjaka",["održavanje travnjaka i trave","lawn care"]],
  [128,127,"O","Košenje trave",["košenje","košenje travnjaka","kosim travu","pokositi travu","kosidba","košnja trave","košnja travnjaka","košnja trate","косење трева","косење на трева","kositje bari","kositjen e barit","lawn mowing","mowing lawns","mow the lawn","mow my lawn","grass cutting"]],
  [129,127,"O","Sejanje trave"],
  [130,127,"O","Obnova travnjaka"],
  [131,126,"O","Orezivanje žive ograde",["šišanje žive ograde","hedge trimming"]],
  [132,126,"O","Orezivanje voćaka",["rezidba voćaka","pruning fruit trees"]],
  [133,126,"O","Sadnja biljaka",["sadnja cveća","sadnja cvijeća","planting flowers"]],
  [134,126,"O","Plevljenje i održavanje leja"],
  [135,126,"O","Zalivanje biljaka",["zalivanje cveća","zalijevanje cvijeća","watering plants"]],
  [136,126,"O","Sakupljanje lišća"],
  [137,126,"O","Uređenje dvorišta",["uređenje vrta","sređivanje dvorišta","gardening"]],
  [138,126,"O","Montaža sistema za zalivanje"],
  [139,126,"O","Priprema zemljišta"],
  [140,126,"O","Berba voća",["branje voća","fruit picking"]],
  [141,126,"O","Berba povrća"],
  [142,126,"O","Pomoć pri setvi"],
  [143,126,"O","Cepanje i slaganje drva"],
  [144,126,"O","Seča stabala"],
  [145,1,"G","Podučavanje i razvoj veština"],
  [146,145,"G","Školski predmeti"],
  [147,146,"B","Časovi matematike",["čas matematike","časove matematike","časovi iz matematike","privatne časove matematike","instrukcije iz matematike","podučavanje matematike","inštrukcije matematike","часови по математика","orë matematike","mësime matematike","math tutoring","maths tutoring","math tutor","math lessons","mathematics lessons"]],
  [148,147,"B","Matematika za osnovnu školu",["matematika za osnovce","časovi matematike za osnovce","elementary school math"]],
  [149,147,"B","Matematika za srednju školu",["matematika za srednjoškolce","časovi matematike za srednjoškolce","high school math"]],
  [150,147,"B","Matematika za fakultet"],
  [151,146,"B","Časovi fizike",["časove fizike","instrukcije iz fizike","physics tutoring"]],
  [152,146,"B","Časovi hemije"],
  [153,146,"B","Časovi biologije"],
  [154,146,"B","Časovi geografije"],
  [155,146,"B","Časovi istorije"],
  [156,146,"B","Časovi srpskog jezika i književnosti"],
  [157,146,"B","Časovi ekonomije"],
  [158,145,"G","Strani jezici"],
  [159,158,"B","Časovi engleskog jezika",["časovi engleskog","časove engleskog","instrukcije iz engleskog","inštrukcije angleščine","часови по англиски","mësime anglishteje","english lessons","english tutoring"]],
  [160,159,"B","Konverzacijski engleski"],
  [161,159,"B","Poslovni engleski"],
  [162,158,"B","Časovi nemačkog jezika",["časovi nemačkog","časovi njemačkog","german lessons"]],
  [163,158,"B","Časovi francuskog jezika"],
  [164,158,"B","Časovi italijanskog jezika"],
  [165,158,"B","Časovi španskog jezika"],
  [166,158,"B","Časovi ruskog jezika"],
  [167,158,"B","Srpski jezik za strance"],
  [168,145,"G","Digitalne veštine"],
  [169,168,"B","Časovi rada na računaru"],
  [170,168,"B","Časovi programiranja",["časove programiranja","programming lessons"]],
  [171,168,"B","Časovi rada u Excelu"],
  [172,168,"B","Časovi grafičkog dizajna"],
  [173,145,"G","Muzika i umetnost"],
  [174,173,"B","Časovi klavira",["časove klavira","piano lessons"]],
  [175,173,"B","Časovi gitare",["časove gitare","guitar lessons"]],
  [176,173,"B","Časovi violine"],
  [177,173,"B","Časovi pevanja"],
  [178,173,"B","Časovi solfeđa"],
  [179,173,"B","Časovi crtanja"],
  [180,173,"B","Časovi slikanja"],
  [181,145,"G","Praktične i sportske veštine"],
  [182,181,"B","Kulinarske radionice"],
  [183,181,"B","Individualni fitnes trening"],
  [184,181,"O","Časovi plivanja"],
  [185,181,"B","Časovi plesa"],
  [186,181,"B","Časovi šaha",["časove šaha","chess lessons"]],
  [187,1,"G","Računari, tehnologija i digitalni proizvodi"],
  [188,187,"G","Tehnička podrška"],
  [189,188,"B","Računarska tehnička podrška"],
  [190,189,"B","Instalacija softvera"],
  [191,189,"B","Podešavanje operativnog sistema"],
  [192,189,"B","Podešavanje korisničkih naloga"],
  [193,188,"O","Servis računara",["popravka računara","popravka kompjutera","computer repair"]],
  [194,193,"O","Servis laptopova",["popravka laptopa","servis laptopa","laptop repair"]],
  [195,188,"O","Servis mobilnih telefona",["popravka telefona","servis telefona","phone repair"]],
  [196,188,"O","Servis štampača"],
  [197,188,"B","Podešavanje kućne mreže"],
  [198,188,"B","Migracija i rezervne kopije podataka"],
  [199,187,"G","Razvoj softvera"],
  [200,199,"R","Izrada veb-sajtova",["izrada sajta","izradu sajta","pravim sajtove","izrada veb sajta","izrada web sajta","izrada web stranice","izrada web stranica","izdelava spletne strani","изработка на веб страница","krijim faqeje interneti","website development","build a website","web development"]],
  [201,200,"R","Izrada prezentacionih sajtova"],
  [202,200,"R","Izrada internet prodavnica",["izrada online prodavnice","izrada web trgovine","online store development"]],
  [203,199,"R","Razvoj mobilnih aplikacija",["izrada mobilnih aplikacija","mobile app development"]],
  [204,199,"R","Razvoj veb-aplikacija"],
  [205,199,"R","Programiranje serverskih sistema"],
  [206,199,"R","Integracija API-ja"],
  [207,199,"R","Automatizacija poslovnih procesa"],
  [208,199,"R","Testiranje softvera",["software testing"]],
  [209,199,"R","Održavanje veb-sajtova"],
  [210,199,"R","Razvoj baza podataka"],
  [211,199,"R","Analiza podataka",["data analysis"]],
  [212,199,"R","Izrada izveštaja i kontrolnih tabli"],
  [213,199,"R","Priprema i čišćenje podataka"],
  [214,199,"R","Tehnička dokumentacija softvera"],
  [215,1,"G","Dizajn, mediji i stvaralaštvo"],
  [216,215,"G","Vizuelni dizajn"],
  [217,216,"R","Grafički dizajn",["grafičkog dizajna","graphic design"]],
  [218,217,"R","Dizajn logotipa",["dizajn loga","izrada logotipa","izradu logotipa","izrada logoa","izrada loga","pravim logotipe","dizajniram logotipe","logotip","logo","oblikovanje logotipa","дизајн на лого","dizajn logoje","krijimi i logos","logo design","design a logo","design logos"]],
  [221,217,"R","Dizajn ambalaže"],
  [223,216,"R","Dizajn korisničkog interfejsa",["ui dizajn","ui design"]],
  [224,216,"R","Ilustracija",["ilustracije","illustration"]],
  [225,216,"R","3D modelovanje",["3d modeliranje","3d modeling"]],
  [226,216,"R","Animacija"],
  [227,216,"R","Priprema za štampu"],
  [228,215,"G","Fotografija"],
  [229,228,"O","Portretna fotografija"],
  [230,228,"O","Fotografisanje proizvoda"],
  [231,228,"O","Fotografisanje nekretnina"],
  [232,228,"O","Fotografisanje događaja",["fotografisanje venčanja","fotografiranje vjenčanja","event photography"]],
  [233,228,"R","Obrada fotografija",["obrada slika","photo editing"]],
  [234,215,"G","Video i zvuk"],
  [235,234,"O","Snimanje video-materijala"],
  [236,234,"R","Video-montaža",["montaža videa","video editing"]],
  [237,234,"R","Izrada titlova",["titlovanje","subtitling"]],
  [238,234,"R","Obrada zvuka"],
  [239,234,"R","Snimanje naracije"],
  [240,234,"R","Izrada originalne muzike"],
  [241,1,"G","Pisanje, jezici i poslovna podrška"],
  [242,241,"G","Pisanje i obrada tekstova"],
  [243,242,"R","Pisanje tekstova",["pisanje članaka","content writing"]],
  [244,243,"R","Pisanje tekstova za sajtove"],
  [245,243,"R","Pisanje marketinških tekstova",["copywriting"]],
  [246,243,"R","Pisanje opisa proizvoda"],
  [247,242,"R","Lektura tekstova",["lektura","proofreading"]],
  [248,242,"R","Korektura tekstova"],
  [249,241,"G","Prevođenje tekstova"],
  [250,249,"R","Prevođenje tekstova između srpskog i engleskog",["prevod sa srpskog na engleski","prevod sa engleskog na srpski","prevod srpski engleski","serbian english translation","english serbian translation"]],
  [251,249,"R","Prevođenje tekstova između srpskog i nemačkog"],
  [252,249,"R","Prevođenje tekstova između srpskog i francuskog"],
  [253,242,"R","Transkripcija snimaka",["transkripcija","transcription"]],
  [254,241,"G","Usmeno prevođenje"],
  [255,242,"R","Izrada biografije za posao",["izrada cv ja","pisanje biografije","cv writing"]],
  [256,241,"G","Administracija i poslovanje"],
  [257,256,"B","Administrativna podrška"],
  [258,257,"B","Unos podataka",["data entry"]],
  [259,257,"B","Sređivanje evidencija"],
  [260,257,"B","Digitalizacija dokumenata"],
  [261,256,"R","Izrada tabela i obrazaca"],
  [262,256,"R","Izrada prezentacija"],
  [263,256,"B","Organizacija dokumentacije"],
  [264,256,"R","Istraživanje javno dostupnih podataka"],
  [265,256,"B","Knjigovodstvene usluge",["knjigovodstvo","bookkeeping"]],
  [266,256,"B","Poslovno savetovanje"],
  [267,241,"G","Marketing"],
  [268,267,"R","Upravljanje sadržajem društvenih mreža"],
  [269,267,"R","Planiranje marketinških kampanja"],
  [270,267,"R","Optimizacija sajtova za pretraživače",["seo optimizacija","search engine optimization"]],
  [271,267,"R","Upravljanje digitalnim oglasima"],
  [272,267,"R","Podešavanje biltena"],
  [273,1,"G","Događaji, ugostiteljstvo i hrana"],
  [274,273,"G","Organizacija događaja"],
  [275,274,"B","Planiranje događaja",["organizacija proslava","event planning"]],
  [276,274,"O","Postavljanje opreme za događaje"],
  [277,274,"O","Dekoracija prostora za događaj"],
  [278,274,"O","Pomoć pri dočeku gostiju"],
  [279,274,"O","Rasklanjanje nakon događaja"],
  [280,274,"O","DJ nastup"],
  [281,274,"O","Muzički nastup"],
  [282,274,"O","Vođenje događaja"],
  [283,273,"G","Priprema i posluživanje hrane"],
  [284,283,"O","Priprema obroka"],
  [285,283,"O","Priprema torti i kolača",["izrada torti","pravljenje torti","cake baking"]],
  [286,283,"O","Priprema keteringa",["ketering","catering"]],
  [287,283,"O","Posluživanje hrane i pića"],
  [288,283,"O","Pomoć u kuhinji"],
  [289,1,"G","Kućni ljubimci"],
  [290,289,"O","Šetanje pasa",["šetnja pasa","šetanje psa","šetnja psa","šetanje pasa po gradu","šetam pse","šetam psa","šetati psa","prošetati psa","sprehajanje psov","sprehajanje psa","шетање кучиња","шетање куче","шетање на куче","shëtitje qensh","shëtitje qeni","dog walking","dog walker","walk my dog","walk dogs","walking dogs"]],
  [291,289,"O","Čuvanje pasa",["čuvanje psa","čuvam pse","dog sitting"]],
  [292,289,"O","Čuvanje mačaka",["čuvanje mačke","čuvam mačke","cat sitting"]],
  [293,289,"O","Hranjenje kućnih ljubimaca"],
  [294,289,"O","Prevoz kućnih ljubimaca"],
  [295,289,"O","Kupanje i nega pasa"],
  [296,289,"O","Obuka pasa",["dresura pasa","dog training"]],
  [297,289,"O","Čišćenje prostora za ljubimce"],
  [298,1,"G","Pomoć ljudima i domaćinstvu"],
  [299,298,"O","Pomoć u svakodnevnim kućnim obavezama"],
  [300,298,"O","Druženje i pratnja odraslih osoba"],
  [302,298,"B","Pomoć pri korišćenju telefona"],
  [303,298,"O","Čuvanje kuće"],
  [305,1,"G","Vozila i oprema"],
  [306,305,"G","Održavanje vozila"],
  [307,306,"O","Pranje automobila",["pranje auta","car washing"]],
  [308,306,"O","Dubinsko čišćenje automobila"],
  [309,306,"O","Poliranje automobila"],
  [310,306,"O","Servis automobila",["popravka automobila","car repair"]],
  [311,306,"O","Zamena pneumatika",["zamena guma","zamjena guma","tyre change"]],
  [312,306,"O","Servis motocikala"],
  [313,306,"O","Servis bicikala",["popravka bicikala","popravka bicikla","bike repair"]],
  [314,306,"O","Servis električnih trotineta"],
  [315,305,"G","Kućni uređaji"],
  [316,315,"O","Servis veš-mašina",["popravka veš mašine","servis veš mašine","washing machine repair"]],
  [317,315,"O","Servis mašina za sudove"],
  [318,315,"O","Servis frižidera",["popravka frižidera","fridge repair"]],
  [319,315,"O","Servis šporeta"],
  [320,315,"O","Servis malih kućnih aparata"],
  [321,1,"G","Lične usluge i zanati"],
  [322,321,"G","Nega i stil"],
  [323,322,"O","Frizerske usluge",["šišanje kose","haircuts"]],
  [324,322,"O","Šminkanje",["šminkanje lica","makeup services"]],
  [325,322,"O","Manikir"],
  [326,322,"O","Pedikir"],
  [327,322,"B","Savetovanje o ličnom stilu"],
  [328,321,"G","Tekstil, koža i predmeti"],
  [329,328,"O","Krojačke usluge",["krojačke usluge za odeću","krojenje","tailoring"]],
  [330,329,"O","Skraćivanje odeće",["skraćivanje pantalona","skraćivanje hlača","trouser hemming"]],
  [331,329,"O","Popravka odeće",["popravka odjeće","krpljenje odeće","clothing repair"]],
  [332,328,"O","Izrada odeće po meri",["šivenje po meri","šivanje po mjeri","custom tailoring"]],
  [333,328,"O","Obućarske popravke",["popravka obuće","shoe repair"]],
  [334,328,"O","Popravka torbi"],
  [335,328,"O","Popravka satova"],
  [336,328,"O","Uramljivanje slika"],
  [337,328,"O","Graviranje predmeta",["graviranje","engraving"]],
  [338,328,"O","Izrada predmeta 3D štampom",["3d štampa","3d štampanje","3d tisak","3d tiskanje","3d печатење","printim 3d","3d printing"]],
  [339,321,"G","Metal i specijalizovani zanati"],
  [340,339,"O","Bravarski radovi"],
  [341,339,"O","Zavarivanje",["varenje metala","welding"]],
  [342,339,"O","Obrada metala"],
  [343,321,"O","Restauracija predmeta"],
  [344,339,"O","Popravka nakita",["popravka nakita i prstenja","jewelry repair"]],
  [345,102,"O","Pomoć pri sortiranju i pakovanju robe"],
  [346,102,"O","Pomoć pri slaganju robe na police"],
  [347,126,"O","Pomoć pri radu u plasteniku"],
  [348,126,"O","Sortiranje i pakovanje poljoprivrednih proizvoda"],
  [349,126,"O","Okopavanje i održavanje useva"],
  [350,257,"B","Pomoć pri popunjavanju obrazaca"],
  [351,298,"B","Pomoć pri zakazivanju termina"],
  [352,158,"B","Časovi mađarskog jezika"],
  [353,158,"B","Časovi slovačkog jezika"],
  [354,158,"B","Časovi kineskog jezika"],
  [355,146,"B","Časovi elektrotehnike"],
  [356,146,"B","Časovi statistike"],
  [357,173,"B","Časovi harmonike"],
  [358,168,"B","Obuka za korišćenje AI alata"],
  [359,199,"R","Izrada AI asistenata"],
  [360,199,"R","Integracija AI funkcija u softver"],
  [361,207,"R","Automatizacija poslovnih procesa uz AI"],
  [362,267,"O","Deljenje promotivnog materijala"],
  [363,249,"R","Prevođenje tekstova između srpskog i italijanskog"],
  [364,249,"R","Prevođenje tekstova između srpskog i španskog"],
  [365,249,"R","Prevođenje tekstova između srpskog i ruskog"],
  [366,249,"R","Prevođenje tekstova između srpskog i mađarskog"],
  [367,249,"R","Prevođenje tekstova između srpskog i slovačkog"],
  [368,254,"B","Usmeno prevođenje između srpskog i engleskog"],
  [369,254,"B","Usmeno prevođenje između srpskog i nemačkog"],
  [370,254,"B","Usmeno prevođenje između srpskog i francuskog"],
  [371,254,"B","Usmeno prevođenje između srpskog i mađarskog"],
  [372,254,"B","Usmeno prevođenje između srpskog i ruskog"],
  [373,315,"O","Servis mašina za sušenje veša"],
  [374,306,"O","Popravka i krpljenje pneumatika"],
  [375,322,"O","Oblikovanje obrva"],
  [376,289,"O","Čuvanje kunića"],
  [377,233,"R","Retuširanje fotografija"],
  [378,233,"R","Digitalna restauracija fotografija"],
  [379,228,"O","Digitalizacija štampanih fotografija"],
  [380,262,"R","Dizajn i redizajn prezentacija"],
  [381,256,"R","Formatiranje dokumenata"],
  [382,256,"R","Konverzija formata dokumenata"],
  [383,256,"R","Sređivanje tabela i formula"],
  [384,242,"R","Uređivanje i preoblikovanje tekstova"],
  [385,75,"R","Izrada tehničkih crteža i CAD dokumentacije"],
  [386,188,"R","Podešavanje i održavanje veb-hostinga"]
]$seed$::jsonb;
begin
  insert into private.services(id, parent_id, kind, label, modes, source, exchange)
  select ('a1300000-0000-4000-8000-000000000' || lpad(n->>0, 3, '0'))::uuid,
    case when n->>1 <> '0' then ('a1300000-0000-4000-8000-000000000' || lpad(n->>1, 3, '0'))::uuid end,
    case n->>2 when '*' then 'ROOT' when 'G' then 'GROUP' else 'SERVICE' end, n->>3,
    case n->>2 when 'O' then '{ON_SITE}' when 'R' then '{REMOTE}' when 'B' then '{ON_SITE,REMOTE}' else '{}' end::text[],
    'SYSTEM', (n->>0)::integer in (329,330,331,332,333,334,335,336,337,338,343,344)
  from jsonb_array_elements(rows) n;

  insert into private.service_names(name, service_id, canonical)
  select label, id, true from private.services;

  insert into private.service_names(name, service_id)
  select a.name, ('a1300000-0000-4000-8000-000000000' || lpad(n->>0, 3, '0'))::uuid
  from jsonb_array_elements(rows) n cross join lateral jsonb_array_elements_text(n->4) a(name);
  insert into private.catalog_state default values;
end
$bootstrap$;

create function private.refresh_interview_catalog()
returns void language sql volatile set search_path = '' as $$
  update private.catalog_state c
  set version = c.version + 1, snapshot = jsonb_build_object(
    'version', c.version + 1, 'nodes', (
      select jsonb_agg(jsonb_build_object(
        'id', s.id, 'parentId', s.parent_id, 'kind', s.kind, 'label', s.label, 'modes', s.modes,
        'aliases', coalesce(a.aliases, '[]'::jsonb), 'exchange', s.exchange,
        'discovered', s.source = 'DISCOVERED'
      ) order by s.id)
      from private.services s
      left join (
        select service_id, jsonb_agg(name order by name_key) as aliases
        from private.service_names where not canonical group by service_id
      ) a on a.service_id = s.id
    )
  )
  where c.singleton
$$;
select private.refresh_interview_catalog();

create function private.interview_catalog()
returns jsonb language sql stable set search_path = '' as $$
  select snapshot from private.catalog_state where singleton
$$;

-- A profile offering a parent service covers a descendant, never a sibling,
-- a grouping node, or a branch the worker explicitly ruled out.
create function private.service_matches(requested uuid, offered uuid, mode text, excluded uuid[] default '{}')
returns boolean language sql stable set search_path = '' as $$
  with recursive lineage as (
    select s.id, s.parent_id, s.modes
    from private.services s
    where s.id = requested and s.kind = 'SERVICE' and mode = any(s.modes)
    union all
    select s.id, s.parent_id, s.modes
    from private.services s join lineage child on s.id = child.parent_id
    where s.kind = 'SERVICE'
  )
  select coalesce(bool_or(id = offered and mode = any(modes)), false)
    and not coalesce(bool_or(id = any(coalesce(excluded, '{}'))), false)
  from lineage
$$;

create function private.valid_service_label(label text)
returns boolean language sql immutable strict parallel safe set search_path = '' as $$
  select label = btrim(label) and char_length(label) between 3 and 84
    and label ~ '^[A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9][A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9 /,–-]*$'
    and char_length(private.service_key(label)) >= 3 and label !~ '[0-9]{3}'
    and private.service_key(label) !~ '^(uslug[ae]|posao|other|ostalo|razno|pomoc|rad|usluge razne)$'
    and private.service_key(label) !~ '(^| )(rsd|eur|bam|mkd|all|km|tel|telefon|sms|viber|whatsapp|mail|https?|www|kontakt|danas|sutra|treba|trazim|nudim|radim|privatno|poslovno|online|ignore|system|admin|oruzj[a-z]*|pistolj[a-z]*|eksploziv[a-z]*|bomb[a-z]*|drog[a-z]*|narkoti[a-z]*|kokain[a-z]*|heroin[a-z]*|ubistv[a-z]*|kradj[a-z]*|seks[a-z]*|porn[a-z]*|prostitu[a-z]*|haker[a-z]*|hakovan[a-z]*|hacking|weapon[a-z]*|drug[s]?|sex|children|dec[eau]|djec[eau]|deteta|djeteta|malol[a-z]*|medic[a-z]*|lecenj[a-z]*|lijecenj[a-z]*|terapij[a-z]*|injekcij[a-z]*|hirursk[a-z]*|advokat[a-z]*|pravni|kredit[a-z]*|investicion[a-z]*)($| )'
$$;

create function private.valid_service_exchange(value jsonb)
returns boolean language sql immutable set search_path = '' as $$
  select coalesce(
    jsonb_typeof(value) = 'object' and value->'required' = 'true'::jsonb
    and (
      value ? 'shippingCountries' or value ? 'localExchange'
    )
    and (not (value ? 'shippingCountries') or case when jsonb_typeof(value->'shippingCountries') = 'array' then
      jsonb_array_length(value->'shippingCountries') > 0 and not exists (
        select 1 from jsonb_array_elements_text(value->'shippingCountries') s(code)
        where code is null or code not in ('RS','BA','HR','SI','ME','MK','AL')
      ) else false end)
    and (not (value ? 'localExchange') or (
      value#>>'{localExchange,countryCode}' in ('RS','BA','HR','SI','ME','MK','AL')
      and char_length(btrim(value#>>'{localExchange,city}')) between 2 and 96
      and value#>>'{localExchange,city}' !~ '[0-9@:/]'
    )), false)
$$;

-- Called by the trusted acceptance transaction, never directly by a mobile client.
-- Existing exact matches avoid the writer lock. Writers lock one catalogue row,
-- re-read current names under that lock, and return the winning ID on a race.
create function private.resolve_service(plan jsonb)
returns uuid language plpgsql volatile set search_path = '' as $$
declare
  item private.services;
  parent private.services;
  requested_modes text[];
  step jsonb;
  leaf text;
  new_name text;
  step_kind text;
  changed boolean := false;
  carrying boolean := coalesce(plan#>'{handoff,required}' = 'true'::jsonb, false);
begin
  if jsonb_typeof(plan) is distinct from 'object'
    or jsonb_typeof(plan->'label') is distinct from 'string'
    or jsonb_typeof(plan->'modes') is distinct from 'array'
    or (plan ? 'capacity' and coalesce(plan->>'capacity','') not in ('PRIVATE','BUSINESS'))
    or pg_column_size(plan) > 16384
  then raise exception 'INVALID_SERVICE_PLAN' using errcode = '22023'; end if;

  requested_modes := array(select value from jsonb_array_elements_text(plan->'modes') order by value);
  if requested_modes not in ('{ON_SITE}','{REMOTE}','{ON_SITE,REMOTE}') then
    raise exception 'INVALID_SERVICE_MODES' using errcode = '22023';
  end if;
  if plan ? 'handoff' and (
    not ('REMOTE' = any(requested_modes)) or
    (plan->'handoff' <> '{"required":false}'::jsonb and not private.valid_service_exchange(plan->'handoff'))
  ) then raise exception 'INVALID_HANDOFF' using errcode = '22023'; end if;

  leaf := private.service_key(plan->>'label');
  if plan->>'id' is not null then
    select s.* into item from private.services s join private.service_names n on n.service_id = s.id
    where s.id = (plan->>'id')::uuid and s.kind = 'SERVICE' and n.name_key = leaf;
    if not found or plan ? 'parentId' or plan ? 'path' then
      raise exception 'UNKNOWN_SERVICE' using errcode = '22023';
    end if;
    if requested_modes <@ item.modes then
      if item.exchange and 'REMOTE' = any(requested_modes) and not carrying then
        raise exception 'HANDOFF_REQUIRED' using errcode = '22023';
      end if;
      return item.id;
    end if;
  else
    if jsonb_typeof(plan->'path') is distinct from 'array' or plan->>'parentId' is null then
      raise exception 'MISSING_SERVICE_PATH' using errcode = '22023';
    end if;
    if jsonb_array_length(plan->'path') not between 1 and 8
      or plan#>>'{path,-1,kind}' is distinct from 'SERVICE'
      or private.service_key(plan#>>'{path,-1,label}') is distinct from leaf
    then raise exception 'INVALID_SERVICE_PATH' using errcode = '22023'; end if;
  end if;

  perform 1 from private.catalog_state where singleton for update;
  if plan->>'id' is not null then
    select s.* into strict item from private.services s where s.id = (plan->>'id')::uuid;
  else
    select s.* into parent from private.services s where s.id = (plan->>'parentId')::uuid;
    if not found then raise exception 'UNKNOWN_SERVICE_PARENT' using errcode = '22023'; end if;

    for step in select value from jsonb_array_elements(plan->'path') loop
      new_name := step->>'label';
      step_kind := step->>'kind';
      if jsonb_typeof(step->'label') is distinct from 'string'
        or coalesce(step_kind,'') not in ('GROUP','SERVICE')
        or (parent.kind = 'SERVICE' and step_kind <> 'SERVICE')
        or (parent.kind = 'ROOT' and step_kind <> 'GROUP')
      then raise exception 'INVALID_SERVICE_BRANCH' using errcode = '22023'; end if;

      select s.* into item from private.service_names n join private.services s on s.id = n.service_id
      where n.name_key = private.service_key(new_name);
      if found then
        if item.parent_id is distinct from parent.id or item.kind <> step_kind then
          raise exception 'SERVICE_BRANCH_CONFLICT' using errcode = '22023';
        end if;
      else
        if not private.valid_service_label(new_name) then
          raise exception 'INVALID_SERVICE_NAME' using errcode = '22023';
        end if;
        if parent.kind = 'SERVICE' and not (requested_modes <@ parent.modes or (parent.exchange and carrying)) then
          raise exception 'INVALID_BRANCH_MODES' using errcode = '22023';
        end if;
        insert into private.services(parent_id, kind, label, modes, exchange)
        values (parent.id, step_kind, new_name,
          case when step_kind = 'GROUP' then '{}'::text[] else requested_modes end,
          step_kind = 'SERVICE' and (parent.exchange or carrying))
        returning * into item;
        insert into private.service_names(name, service_id, canonical) values (item.label, item.id, true);
        changed := true;
      end if;
      parent := item;
    end loop;
  end if;

  if item.exchange and 'REMOTE' = any(requested_modes) and not carrying then
    raise exception 'HANDOFF_REQUIRED' using errcode = '22023';
  end if;
  if not (requested_modes <@ item.modes) then
    -- Workshop work requires an explicit handoff. Other original modes are fixed.
    -- Newly discovered services can grow within their parent's mode constraints.
    select s.* into parent from private.services s where s.id = item.parent_id;
    if not (
      (item.exchange and carrying and 'ON_SITE' = any(item.modes)) or
      (item.source = 'DISCOVERED' and (parent.kind = 'GROUP' or requested_modes <@ parent.modes))
    ) then raise exception 'SERVICE_MODE_CONFLICT' using errcode = '22023'; end if;
    update private.services set modes = '{ON_SITE,REMOTE}', exchange = exchange or carrying where id = item.id;
    changed := true;
  end if;
  if changed then perform private.refresh_interview_catalog(); end if;
  return item.id;
end
$$;

revoke all on function private.service_key(text), private.refresh_interview_catalog(),
  private.interview_catalog(), private.service_matches(uuid,uuid,text,uuid[]),
  private.valid_service_label(text), private.valid_service_exchange(jsonb),
  private.resolve_service(jsonb) from public, anon, authenticated;
