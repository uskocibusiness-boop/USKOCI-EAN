export const languages = {
  'sr-Latn':'Srpski (latinica)','sr-Cyrl':'Српски (ћирилица)',bs:'Bosanski',hr:'Hrvatski',
  sl:'Slovenščina',mk:'Македонски',sq:'Shqip',en:'English',
}

const entries = {
  WARN: ["Upozorenje podrške","Упозорење подршке","Upozorenje podrške","Upozorenje podrške","Opozorilo podpore","Предупредување од поддршката","Paralajmërim nga mbështetja","Warning from support"],
  SUSPEND: ["Obaveštenje o ograničenju naloga","Обавештење о ограничењу налога","Obavještenje o ograničenju računa","Obavijest o ograničenju računa","Obvestilo o omejitvi računa","Известување за ограничување на сметката","Njoftim për kufizimin e llogarisë","Account restriction notice"],
  supportMessage: ["Poruka podrške","Порука подршке","Poruka podrške","Poruka podrške","Sporočilo podpore","Порака од поддршката","Mesazh nga mbështetja","Message from support"],
  respond: ["Odgovorite","Одговорите","Odgovorite","Odgovorite","Odgovorite","Одговорете","Përgjigjuni","Reply"],
  request: ["Podrška traži dopunu","Подршка тражи допуну","Podrška traži dopunu","Podrška traži dopunu","Podpora prosi za dopolnitev","Поддршката бара дополнување","Mbështetja kërkon më shumë të dhëna","Support needs more information"],
  imposed: ["Ograničenje je uvedeno.","Ограничење је уведено.","Ograničenje je uvedeno.","Ograničenje je uvedeno.","Omejitev je uvedena.","Ограничувањето е воведено.","Kufizimi u vendos.","A restriction was applied."],
  lifted: ["Ograničenje je ukinuto.","Ограничење је укинуто.","Ograničenje je ukinuto.","Ograničenje je ukinuto.","Omejitev je odpravljena.","Ограничувањето е укинато.","Kufizimi u hoq.","The restriction has been lifted."],
  ABUSE: ["Uznemiravanje ili vređanje","Узнемиравање или вређање","Uznemiravanje ili vrijeđanje","Uznemiravanje ili vrijeđanje","Nadlegovanje ali žaljenje","Вознемирување или навредување","Ngacmim ose fyerje","Harassment or abuse"],
  PERSONAL_DATA: ["Otkrivanje privatnih podataka","Откривање приватних података","Otkrivanje privatnih podataka","Otkrivanje privatnih podataka","Razkritje zasebnih podatkov","Откривање приватни податоци","Zbulim i të dhënave private","Disclosure of private information"],
  SPAM: ["Neželjene ili ponovljene poruke","Нежељене или поновљене поруке","Neželjene ili ponovljene poruke","Neželjene ili ponovljene poruke","Neželena ali ponavljajoča se sporočila","Несакани или повторени пораки","Mesazhe të padëshiruara ose të përsëritura","Unwanted or repeated messages"],
  DANGER: ["Ugrožavanje bezbednosti","Угрожавање безбедности","Ugrožavanje sigurnosti","Ugrožavanje sigurnosti","Ogrožanje varnosti","Загрозување на безбедноста","Rrezikim i sigurisë","Threat to safety"],
  DECEPTION: ["Obmanjujući sadržaj","Обмањујући садржај","Obmanjujući sadržaj","Obmanjujući sadržaj","Zavajajoča vsebina","Содржина што доведува во заблуда","Përmbajtje mashtruese","Misleading content"],
  PERSON: ["Javni profil i fotografija se skrivaju. Pristup nalogu ostaje.","Јавни профил и фотографија се скривају. Приступ налогу остаје.","Javni profil i fotografija se skrivaju. Pristup računu ostaje.","Javni profil i fotografija se skrivaju. Pristup računu ostaje.","Javni profil in fotografija se skrijeta. Dostop do računa ostane.","Јавниот профил и фотографијата се кријат. Пристапот до сметката останува.","Profili publik dhe fotografia fshihen nga pamja. Qasja në llogari mbetet.","The public profile and photo are hidden. Account access continues."],
  TASK: ["Zadatak se uklanja iz pretrage i ne prima nove prijave.","Задатак се уклања из претраге и не прима нове пријаве.","Zadatak se uklanja iz pretrage i ne prima nove prijave.","Zadatak se uklanja iz pretraživanja i ne prima nove prijave.","Naloga se odstrani iz iskanja in ne sprejema novih prijav.","Задачата се отстранува од пребарувањето и не прима нови пријави.","Detyra hiqet nga kërkimi dhe nuk pranon aplikime të reja.","The task is removed from search and no longer accepts applications."],
  MESSAGE: ["Poruka i njen prilog se skrivaju.","Порука и њен прилог се скривају.","Poruka i njen prilog se skrivaju.","Poruka i njezin privitak se skrivaju.","Sporočilo in priponka se skrijeta.","Пораката и прилогот се кријат.","Mesazhi dhe bashkëngjitja nuk shfaqen.","The message and its attachment are hidden."],
  QUESTION: ["Pitanje se skriva zajedno sa odgovorom.","Питање се скрива заједно са одговором.","Pitanje se skriva zajedno s odgovorom.","Pitanje se skriva zajedno s odgovorom.","Vprašanje se skrije skupaj z odgovorom.","Прашањето се крие заедно со одговорот.","Pyetja dhe përgjigjja nuk shfaqen.","The question and its answer are hidden."],
  ANSWER: ["Odgovor se skriva. Pitanje ostaje vidljivo.","Одговор се скрива. Питање остаје видљиво.","Odgovor se skriva. Pitanje ostaje vidljivo.","Odgovor se skriva. Pitanje ostaje vidljivo.","Odgovor se skrije. Vprašanje ostane vidno.","Одговорот се крие. Прашањето останува видливо.","Përgjigjja nuk shfaqet. Pyetja mbetet e dukshme.","The answer is hidden. The question stays visible."],
  REVIEW: ["Ocena se skriva i izuzima iz proseka.","Оцена се скрива и изузима из просека.","Ocjena se skriva i izuzima iz prosjeka.","Ocjena se skriva i izuzima iz prosjeka.","Ocena se skrije in ne šteje v povprečje.","Оцената се крие и се исклучува од просекот.","Vlerësimi nuk shfaqet dhe përjashtohet nga mesatarja.","The review is hidden and excluded from the average."],
  AGREEMENT: ["Kontakt se ograničava. Završetak, prigovor i prekid ostaju dostupni.","Контакт се ограничава. Завршетак, приговор и прекид остају доступни.","Kontakt se ograničava. Završetak, prigovor i prekid ostaju dostupni.","Kontakt se ograničava. Dovršetak, prigovor i prekid ostaju dostupni.","Stik je omejen. Zaključek, ugovor in prekinitev ostanejo na voljo.","Контактот се ограничува. Завршувањето, приговорот и прекинот остануваат достапни.","Kontakti kufizohet. Përfundimi, kundërshtimi dhe ndërprerja mbeten të mundshme.","Contact is restricted. Both parties can still complete, dispute or end the agreement."],
  home: ["Privatnost i podrška","Приватност и подршка","Privatnost i podrška","Privatnost i podrška","Zasebnost in pomoč","Приватност и поддршка","Privatësia dhe ndihma","Privacy and support"],
  language: ["Jezik","Језик","Jezik","Jezik","Jezik","Јазик","Gjuha","Language"],
  local: ["Lokalna proba · Samo izmišljeni podaci","Локална проба · Само измишљени подаци","Lokalna proba · Samo izmišljeni podaci","Lokalna proba · Samo izmišljeni podaci","Lokalni preizkus · Samo izmišljeni podatki","Локален тест · Само измислени податоци","Provë lokale · Vetëm të dhëna të sajuara","Local test · Fictional data only"],
  ask: ["Kako možemo da pomognemo?","Како можемо да помогнемо?","Kako vam možemo pomoći?","Kako vam možemo pomoći?","Kako vam lahko pomagamo?","Како можеме да помогнеме?","Si mund t’ju ndihmojmë?","How can we help?"],
  brisanje: ["Brisanje naloga","Брисање налога","Brisanje naloga","Brisanje računa","Izbris računa","Бришење на сметката","Fshirja e llogarisë","Delete an account"],
  podrska: ["Pomoć i podrška","Помоћ и подршка","Pomoć i podrška","Pomoć i podrška","Pomoč in podpora","Помош и поддршка","Ndihmë dhe mbështetje","Help and support"],
  prigovor: ["Prigovor ili prijava","Приговор или пријава","Prigovor ili prijava","Prigovor ili prijava","Ugovor ali prijava","Приговор или пријава","Ankesë ose raportim","Complaint or report"],
  privatnost: ["Moji podaci i prava","Моји подаци и права","Moji podaci i prava","Moji podaci i prava","Moji podatki in pravice","Мои податоци и права","Të dhënat dhe të drejtat e mia","My data and rights"],
  predmeti: ["Moji zahtevi i žalbe","Моји захтеви и жалбе","Moji zahtjevi i žalbe","Moji zahtjevi i žalbe","Moji zahtevki in pritožbe","Мои барања и жалби","Kërkesat dhe apelimet e mia","My requests and appeals"],
  choose: ["Izaberite temu","Изаберите тему","Izaberite temu","Odaberite temu","Izberite temo","Изберете тема","Zgjidhni temën","Choose a topic"],
  contact: ["Nemate pristup nalogu?","Немате приступ налогу?","Nemate pristup nalogu?","Ne možete pristupiti računu?","Nimate dostopa do računa?","Немате пристап до сметката?","Nuk keni qasje në llogari?","Can’t access your account?"],
  write: ["Pišite nam na","Пишите нам на","Pišite nam na","Pišite nam na","Pišite nam na","Пишете ни на","Na shkruani në","Contact us at"],
  safe: ["Ukratko opišite zahtev. Ne šaljite lozinku, kod ili dokument. Za izmene ćemo prvo proveriti identitet.","Укратко опишите захтев. Не шаљите лозинку, код или документ. За измене ћемо прво проверити идентитет.","Ukratko opišite zahtjev. Ne šaljite lozinku, kod ili dokument. Za izmjene ćemo prvo provjeriti identitet.","Ukratko opišite zahtjev. Ne šaljite lozinku, kôd ili dokument. Za izmjene ćemo prvo provjeriti identitet.","Na kratko opišite zahtevo. Ne pošiljajte gesla, kode ali dokumenta. Pred spremembami bomo preverili identiteto.","Накратко опишете го барањето. Не праќајте лозинка, код или документ. Прво ќе го провериме идентитетот.","Përshkruani shkurt kërkesën. Mos dërgoni fjalëkalim, kod apo dokument. Përpara ndryshimeve do të verifikojmë identitetin.","Briefly describe your request. Never send a password, code or identity document. We verify identity before making changes."],
  policy: ["Politika privatnosti","Политика приватности","Politika privatnosti","Pravila privatnosti","Pravilnik o zasebnosti","Политика на приватност","Politika e privatësisë","Privacy policy"],
  verify: ["Prvo potvrdite adresu e-pošte za USKOČI. Slanje koda ne menja nalog.","Прво потврдите адресу е-поште за USKOČI. Слање кода не мења налог.","Prvo potvrdite adresu e-pošte za USKOČI. Slanje koda ne mijenja nalog.","Prvo potvrdite adresu e-pošte za USKOČI. Slanje koda ne mijenja račun.","Najprej potrdite e-naslov računa USKOČI. Pošiljanje kode ne spremeni računa.","Прво потврдете ја е-поштата за USKOČI. Испраќањето код не ја менува сметката.","Së pari konfirmoni emailin për USKOČI. Dërgimi i kodit nuk e ndryshon llogarinë.","First verify your USKOČI email address. Sending a code leaves your account unchanged."],
  address: ["Adresa e-pošte","Адреса е-поште","Adresa e-pošte","Adresa e-pošte","E-naslov","Е-пошта","Adresa e emailit","Email address"],
  send: ["Pošaljite kod","Пошаљите код","Pošaljite kod","Pošaljite kôd","Pošljite kodo","Испратете код","Dërgoni kodin","Send code"],
  code: ["Šestocifreni kod","Шестоцифрени код","Šestocifreni kod","Šesteroznamenkasti kôd","Šestmestna koda","Шестцифрен код","Kodi me gjashtë shifra","Six-digit code"],
  sent: ["Ako postoji nalog za ovu adresu, proverite poštu i neželjene poruke.","Ако постоји налог за ову адресу, проверите пошту и нежељене поруке.","Ako postoji nalog za ovu adresu, provjerite poštu i neželjene poruke.","Ako postoji račun za tu adresu, provjerite e-poštu i neželjene poruke.","Če imate račun s tem naslovom, preverite e-pošto in vsiljeno pošto.","Ако има сметка со оваа адреса, проверете ја поштата и несаканите пораки.","Nëse ka llogari me këtë adresë, kontrolloni emailin dhe postën e padëshiruar.","If this email belongs to an account, check your inbox and spam folder."],
  continue: ["Potvrdite kod","Потврдите код","Potvrdite kod","Potvrdite kôd","Potrdite kodo","Потврдете го кодот","Konfirmoni kodin","Verify code"],
  change: ["Promenite adresu","Промените адресу","Promijenite adresu","Promijenite adresu","Spremenite naslov","Сменете ја адресата","Ndryshoni adresën","Change address"],
  again: ["Pošaljite ponovo","Пошаљите поново","Pošaljite ponovo","Pošaljite ponovno","Pošljite znova","Испратете повторно","Dërgojeni përsëri","Resend code"],
  signed: ["Potvrđena adresa","Потврђена адреса","Potvrđena adresa","Potvrđena adresa","Potrjen naslov","Потврдена адреса","Adresa e verifikuar","Verified email"],
  logout: ["Odjavite se","Одјавите се","Odjavite se","Odjavite se","Odjavite se","Одјавете се","Dilni","Sign out"],
  info: ["Šta se dešava sa podacima","Шта се дешава са подацима","Šta se dešava s podacima","Što se događa s podacima","Kaj se zgodi s podatki","Што се случува со податоците","Çfarë ndodh me të dhënat","What happens to your data"],
  effect: ["Gubite pristup nalogu. Profil i objave se povlače. Prvo sačuvajte kopiju podataka i završite aktivne dogovore.","Губите приступ налогу. Профил и објаве се повлаче. Прво сачувајте копију података и завршите активне договоре.","Gubite pristup nalogu. Profil i objave se povlače. Prvo sačuvajte kopiju podataka i završite aktivne dogovore.","Gubite pristup računu. Profil i objave povlače se. Najprije spremite kopiju podataka i dovršite aktivne dogovore.","Izgubili boste dostop do računa. Profil in objave se umaknejo. Najprej shranite kopijo podatkov in dokončajte aktivne dogovore.","Го губите пристапот до сметката. Профилот и објавите се повлекуваат. Прво зачувајте копија од податоците и завршете ги активните договори.","Humbisni qasjen në llogari. Profili dhe postimet hiqen. Ruani një kopje të të dhënave dhe përfundoni marrëveshjet aktive.","You lose access to your account. Your profile and posts are withdrawn. Save a copy of your data and finish active agreements first."],
  hold: ["Brisanje datoteka i prijave ide naknadno. Potrebni zapisi o dogovorima, sporovima i potvrdama mogu ostati sačuvani.","Брисање датотека и пријаве иде накнадно. Потребни записи о договорима, споровима и потврдама могу остати сачувани.","Brisanje datoteka i prijave slijedi naknadno. Potrebni zapisi o dogovorima, sporovima i potvrdama mogu ostati sačuvani.","Datoteke i podaci za prijavu brišu se naknadno. Nužni zapisi o dogovorima, sporovima i potvrdama mogu ostati pohranjeni.","Datoteke in prijavni podatki se izbrišejo pozneje. Nujni zapisi o dogovorih, sporih in potrditvah se lahko ohranijo.","Датотеките и податоците за најава се бришат подоцна. Потребните записи за договори, спорови и потврди може да се задржат.","Skedarët dhe të dhënat e hyrjes fshihen më vonë. Të dhënat e nevojshme për marrëveshjet, mosmarrëveshjet dhe konfirmimet mund të ruhen.","Files and sign-in details are removed later. Necessary records of agreements, disputes and confirmations may be retained."],
  match: ["Ponovo unesite potvrđenu adresu","Поново унесите потврђену адресу","Ponovo unesite potvrđenu adresu","Ponovno unesite potvrđenu adresu","Znova vnesite potrjeni naslov","Повторно внесете ја потврдената адреса","Rishkruani adresën e verifikuar","Enter the verified email again"],
  consent: ["Razumem posledice i tražim brisanje svog naloga.","Разумем последице и тражим брисање свог налога.","Razumijem posljedice i tražim brisanje svog naloga.","Razumijem posljedice i tražim brisanje svojeg računa.","Razumem posledice in zahtevam izbris svojega računa.","Ги разбирам последиците и барам бришење на мојата сметка.","I kuptoj pasojat dhe kërkoj fshirjen e llogarisë sime.","I understand the consequences and request deletion of my account."],
  delete: ["Zatražite brisanje naloga","Затражите брисање налога","Zatražite brisanje naloga","Zatražite brisanje računa","Zahtevajte izbris računa","Побарајте бришење на сметката","Kërkoni fshirjen e llogarisë","Request account deletion"],
  received: ["Zahtev za brisanje je primljen.","Захтев за брисање је примљен.","Zahtjev za brisanje je primljen.","Zahtjev za brisanje je primljen.","Zahteva za izbris je prejeta.","Барањето за бришење е примено.","Kërkesa e fshirjes u pranua.","We received your deletion request."],
  check: ["Proverite status","Проверите статус","Provjerite status","Provjerite status","Preverite stanje","Проверете го статусот","Kontrolloni statusin","Check status"],
  uncertain: ["Nismo dobili potvrdu. Pre novog zahteva proverite status.","Нисмо добили потврду. Пре новог захтева проверите статус.","Nismo dobili potvrdu. Prije novog zahtjeva provjerite status.","Nismo dobili potvrdu. Prije novog zahtjeva provjerite status.","Potrditve nismo prejeli. Pred novo zahtevo preverite stanje.","Нема потврда. Пред ново барање проверете го статусот.","Nuk kemi konfirmim. Kontrolloni statusin përpara një kërkese tjetër.","We have no confirmation yet. Check the status before making a new request."],
  active: ["Prvo završite aktivne dogovore. Ako nemate pristup, obratite se podršci.","Прво завршите активне договоре. Ако немате приступ, обратите се подршци.","Prvo završite aktivne dogovore. Ako nemate pristup, obratite se podršci.","Najprije dovršite aktivne dogovore. Ako nemate pristup, obratite se podršci.","Najprej dokončajte aktivne dogovore. Če nimate dostopa, se obrnite na podporo.","Прво завршете ги активните договори. Ако немате пристап, обратете се на поддршката.","Përfundoni marrëveshjet aktive. Nëse nuk keni qasje, kontaktoni mbështetjen.","Finish your active agreements first. If you have lost access, please contact support."],
  personal: ["Opišite šta želite da proverite, ispravite, dobijete ili uklonite.","Опишите шта желите да проверите, исправите, добијете или уклоните.","Opišite šta želite provjeriti, ispraviti, dobiti ili ukloniti.","Opišite što želite provjeriti, ispraviti, dobiti ili ukloniti.","Opišite, kaj želite preveriti, popraviti, prejeti ali odstraniti.","Опишете што сакате да проверите, да поправите, да добиете или да отстраните.","Përshkruani çfarë dëshironi të kontrolloni, korrigjoni, merrni ose hiqni.","Tell us what you want to check, correct, receive or remove."],
  report: ["Navedite sadržaj, mesto u aplikaciji, razlog prijave i željeni ishod. Za hitnu opasnost pozovite lokalnu hitnu službu.","Наведите садржај, место у апликацији, разлог пријаве и жељени исход. За хитну опасност позовите локалну хитну службу.","Navedite sadržaj, mjesto u aplikaciji, razlog prijave i željeni ishod. Za hitnu opasnost pozovite lokalnu hitnu službu.","Navedite sadržaj, mjesto u aplikaciji, razlog prijave i željeni ishod. Ako ste u opasnosti, nazovite hitnu službu.","Navedite vsebino, mesto v aplikaciji, razlog in želeni izid. Ob neposredni nevarnosti pokličite nujno pomoč.","Наведете ги содржината, местото во апликацијата, причината и посакуваниот исход. При опасност јавете се во итната служба.","Jepni përmbajtjen, vendin në aplikacion, arsyen e raportimit dhe rezultatin e kërkuar. Në rrezik të menjëhershëm telefononi urgjencën lokale.","Identify the content, its location in the app, why you are reporting it and the outcome you want. In immediate danger call local emergency services."],
  help: ["Opišite problem i navedite kada se desio.","Опишите проблем и наведите када се десио.","Opišite problem i navedite kada se dogodio.","Opišite problem i navedite kada se dogodio.","Opišite težavo in povejte, kdaj se je pojavila.","Опишете го проблемот и кога се случи.","Përshkruani problemin dhe kur ndodhi.","Describe the problem and when it happened."],
  topic: ["Tema","Тема","Tema","Tema","Tema","Тема","Tema","Topic"],
  SERVICE: ["Usluga i dogovori","Услуга и договори","Usluga i dogovori","Usluga i dogovori","Storitev in dogovori","Услуга и договори","Shërbimi dhe marrëveshjet","Service and agreements"],
  TECHNICAL: ["Tehnički problem","Технички проблем","Tehnički problem","Tehnički problem","Tehnična težava","Технички проблем","Problem teknik","Technical issue"],
  SAFETY: ["Bezbednost i sadržaj","Безбедност и садржај","Sigurnost i sadržaj","Sigurnost i sadržaj","Varnost in vsebina","Безбедност и содржина","Siguria dhe përmbajtja","Safety and content"],
  PRIVACY: ["Privatnost","Приватност","Privatnost","Privatnost","Zasebnost","Приватност","Privatësia","Privacy"],
  message: ["Poruka","Порука","Poruka","Poruka","Sporočilo","Порака","Mesazhi","Message"],
  sendRequest: ["Pošaljite zahtev","Пошаљите захтев","Pošaljite zahtjev","Pošaljite zahtjev","Pošljite zahtevek","Испратете барање","Dërgoni kërkesën","Send request"],
  RECEIVED: ["Primljeno","Примљено","Primljeno","Primljeno","Prejeto","Примено","Marrë","Received"],
  IN_REVIEW: ["U obradi","У обради","U obradi","U obradi","V obravnavi","Се разгледува","Në shqyrtim","In review"],
  WAITING: ["Čekamo odgovor","Чекамо одговор","Čekamo odgovor","Čekamo odgovor","Čakamo na odgovor","Се чека одговор","Presim përgjigje","Awaiting your reply"],
  DECIDED: ["Odluka je doneta","Одлука је донета","Odluka je donesena","Odluka je donesena","Odločitev sprejeta","Донесена одлука","Vendimi u mor","Decision made"],
  APPEAL: ["Žalba u obradi","Жалба у обради","Žalba u obradi","Žalba u obradi","Pritožba v obravnavi","Жалбата се разгледува","Apeli në shqyrtim","Appeal in review"],
  CLOSED: ["Zatvoreno","Затворено","Zatvoreno","Zatvoreno","Zaprto","Затворено","Mbyllur","Closed"],
  OWNER: ["Vi","Ви","Vi","Vi","Vi","Вие","Ju","You"],
  AGENT: ["Podrška","Подршка","Podrška","Podrška","Podpora","Поддршка","Mbështetja","Support"],
  reply: ["Pošaljite dopunu","Пошаљите допуну","Pošaljite dopunu","Pošaljite dopunu","Pošljite dopolnitev","Испратете дополнување","Dërgoni sqarimin","Send follow-up"],
  reason: ["Obrazložite žalbu","Образложите жалбу","Obrazložite žalbu","Obrazložite žalbu","Utemeljite pritožbo","Образложете ја жалбата","Shpjegoni arsyen e apelit","Explain your appeal"],
  appeal: ["Uložite žalbu","Уложите жалбу","Uložite žalbu","Uložite žalbu","Vložite pritožbo","Поднесете жалба","Paraqitni apel","Submit appeal"],
  requested: ["Sačuvajte broj predmeta. Odgovor možete proveriti na ovoj stranici.","Сачувајте број предмета. Одговор можете проверити на овој страници.","Sačuvajte broj predmeta. Odgovor možete provjeriti na ovoj stranici.","Spremite broj predmeta. Odgovor možete provjeriti na ovoj stranici.","Shranite številko zahtevka. Odgovor lahko preverite tukaj.","Зачувајте го бројот на предметот. Одговорот проверете го тука.","Ruani numrin e çështjes. Përgjigjen mund ta kontrolloni këtu.","Save the case number. You can check the reply on this page."],
  empty: ["Još nemate zahteve.","Још немате захтеве.","Još nemate zahtjeve.","Još nemate zahtjeva.","Nimate še zahtevkov.","Немате барања.","Nuk keni ende kërkesa.","You have no requests yet."],
  older: ["Prikažite starije","Прикажите старије","Prikažite starije","Prikažite starije","Pokažite starejše","Прикажете постари","Shfaqni më të vjetrat","Show older"],
  cancel: ["Odustanite","Одустаните","Odustanite","Odustanite","Prekliči","Откажете","Anuloni","Cancel"],
  retry: ["Pokušajte ponovo","Покушајте поново","Pokušajte ponovo","Pokušajte ponovno","Poskusite znova","Обидете се повторно","Provoni përsëri","Try again"],
  unavailable: ["Trenutno nije dostupno. Pokušajte ponovo ili nam pišite.","Тренутно није доступно. Покушајте поново или нам пишите.","Trenutno nije dostupno. Pokušajte ponovo ili nam pišite.","Trenutačno nije dostupno. Pokušajte ponovno ili nam pišite.","Trenutno ni na voljo. Poskusite znova ali nam pišite.","Моментално не е достапно. Обидете се повторно или пишете ни.","Nuk është në dispozicion. Provoni përsëri ose na shkruani.","Currently unavailable. Try again or contact us."],
  badCode: ["Proverite kod ili zatražite novi.","Проверите код или затражите нови.","Provjerite kod ili zatražite novi.","Provjerite kôd ili zatražite novi.","Preverite kodo ali zahtevajte novo.","Проверете го кодот или побарајте нов.","Kontrolloni kodin ose kërkoni një të ri.","Check your code or request a new one."],
  mismatch: ["Unesite adresu koju ste upravo potvrdili.","Унесите адресу коју сте управо потврдили.","Unesite adresu koju ste upravo potvrdili.","Unesite adresu koju ste upravo potvrdili.","Vnesite naslov, ki ste ga pravkar potrdili.","Внесете ја адресата што ја потврдивте.","Jepni adresën që sapo verifikuat.","Enter the email you just verified."],
  expired: ["Vreme je isteklo. Potvrdite adresu ponovo.","Време је истекло. Потврдите адресу поново.","Vrijeme je isteklo. Potvrdite adresu ponovo.","Vrijeme je isteklo. Ponovno potvrdite adresu.","Čas je potekel. Znova potrdite naslov.","Времето истече. Повторно потврдете ја адресата.","Koha mbaroi. Verifikoni adresën përsëri.","Your session expired. Verify your email again."],
  invalid: ["Proverite unete podatke.","Проверите унете податке.","Provjerite unesene podatke.","Provjerite unesene podatke.","Preverite vnesene podatke.","Проверете ги внесените податоци.","Kontrolloni të dhënat.","Check the information you entered."],
  slow: ["Sačekajte pre novog pokušaja.","Сачекајте пре новог покушаја.","Sačekajte prije novog pokušaja.","Pričekajte prije novog pokušaja.","Počakajte pred novim poskusom.","Почекајте пред нов обид.","Prisni para se të provoni sërish.","Please wait before trying again."],
  stale: ["Podaci su se promenili. Ponovo otvorite stranicu ili predmet.","Подаци су се променили. Поново отворите страницу или предмет.","Podaci su se promijenili. Ponovo otvorite stranicu ili predmet.","Podaci su se promijenili. Ponovno otvorite stranicu ili predmet.","Podatki so se spremenili. Znova odprite stran ali zahtevek.","Податоците се променети. Отворете ја страницата или предметот повторно.","Të dhënat ndryshuan. Rihapni faqen ose çështjen.","The information has changed. Reopen the page or case."],
  busy: ["Šaljemo…","Шаљемо…","Šaljemo…","Šaljemo…","Pošiljanje…","Испраќање…","Po dërgohet…","Sending…"],
  loading: ["Učitavanje…","Учитавање…","Učitavanje…","Učitavanje…","Nalaganje…","Вчитување…","Duke u ngarkuar…","Loading…"],
  letter: ["Odgovore pratite u svojim zahtevima. Za žalbu otvorite predmet sa odlukom.","Одговоре пратите у својим захтевима. За жалбу отворите предмет са одлуком.","Odgovore pratite u svojim zahtjevima. Za žalbu otvorite predmet s odlukom.","Odgovore pratite u svojim zahtjevima. Za žalbu otvorite predmet s odlukom.","Odgovore preverite v zahtevkih. Za pritožbo odprite zahtevek z odločitvijo.","Одговорите се во барањата. За жалба отворете го предметот со одлука.","Kontrolloni përgjigjet te kërkesat tuaja. Për apel hapni çështjen me vendim.","View replies in your requests. To appeal a decision, open the relevant case."],
  session: ["Imate do 10 minuta da završite zahtev.","Имате до 10 минута да завршите захтев.","Imate do 10 minuta da završite zahtjev.","Imate do 10 minuta da završite zahtjev.","Za oddajo zahtevka imate do 10 minut.","Имате до 10 минути да го завршите барањето.","Keni deri në 10 minuta për të përfunduar kërkesën.","You have up to 10 minutes to complete your request."],
}

export function labels(locale) {
  const index = Object.keys(languages).indexOf(locale)
  return Object.fromEntries(Object.entries(entries).map(([key,row]) => [key,row[Math.max(0,index)]]))
}

// An inbox row has no version. Its opening marker is only supplied while the
// first event is current. History pages retain it for that event alone.
function initialMessage(item) {
  return item.topic==='SERVICE' && item.status==='WAITING' &&
    (item.version===1 || (item.version==null && item.initialNotice?.version===1))
}
function openingTitle(item,t) {
  const first=item.initialNotice
  if (first?.version===1 && (first.kind==='WARN' || first.kind==='SUSPEND')) return t[first.kind]
  return t.supportMessage
}
export function caseStatus(item,t) {
  return initialMessage(item) ? openingTitle(item,t) : t[item.status]
}
export function replyTitle(item,t) {
  return item.status==='WAITING' && !initialMessage(item) ? t.reply : t.respond
}
export function eventTitle(item,entry,t) {
  if (entry.role!=='AGENT') return
  if (entry.kind==='REQUEST') {
    return entry.position===1 && item.topic==='SERVICE' ? openingTitle(item,t) : t.request
  }
  if (entry.kind==='DECIDE') {
    if (entry.position!==1 || !item.notice) return t.DECIDED
    const first=item.initialNotice
    return first?.version===1 && (first.kind==='WARN' || first.kind==='SUSPEND')
      ? t.imposed+' '+openingTitle(item,t) : t.imposed
  }
}
export function decisionLines(notice,t) {
  if (!notice || typeof notice.active!=='boolean') return []
  const effect=['PERSON','TASK','MESSAGE','QUESTION','ANSWER','REVIEW','AGREEMENT'].includes(notice.targetKind)
    ? t[notice.targetKind] : undefined
  const reason=['ABUSE','PERSONAL_DATA','SPAM','DANGER','DECEPTION'].includes(notice.basis)
    ? t[notice.basis] : undefined
  return [notice.active ? effect : t.lifted,reason].filter(Boolean)
}
