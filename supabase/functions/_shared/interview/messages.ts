import { isLanguage } from '../region/markets.ts'

// Short plain-language prompts. Serbian Cyrillic is rendered only for these
// fixed phrases, never by rewriting user content, currencies or place names.
const sr = {
  need: 'Šta treba da se uradi?',
  worker: 'Koje poslove želite da radite?',
  specify: 'Kako se zove usluga? Dovoljan je kratak naziv posla.',
  single: 'Koji od tih poslova želite prvo da objavite?',
  mode: 'Da li se posao radi na terenu ili na daljinu?',
  modeConflict: 'Ovaj posao traži dolazak. Da li Vam odgovara rad na terenu ili Vam treba druga usluga?',
  capacity: 'Da li ovu uslugu pružate privatno ili poslovno?',
  handoff: 'Kako predajete predmet? Napišite grad za ličnu predaju ili države za slanje.',
  handoffNeed: 'Da li se sve šalje digitalno ili treba predati i neki predmet?',
  locations: 'Gde treba da se uradi posao? Za početak je dovoljan grad ili naselje.',
  route: 'Odakle se polazi i gde se stiže?',
  areas: 'U kom gradu ili naselju radite?',
  radius: 'Koliko kilometara od tog mesta možete da putujete? Izaberite od 1 do 500 km.',
  people: 'Koliko ljudi Vam treba? Možete da navedete od 1 do 50.',
  time: 'Kada Vam odgovara? Možete da navedete dan ili da ostavite termin po dogovoru.',
  timeEnd: 'Do koliko sati traje posao ili koliko će trajati?',
  timeGap: 'Sat se tada pomera unapred. Koje drugo vreme Vam odgovara?',
  timeAmbiguous: 'Taj sat se ponavlja. Napišite vreme sa oznakom UTC ili izaberite drugo vreme.',
  past: 'Taj termin je prošao. Kada Vam odgovara sledeći?',
  duration: 'Koliko sati ili minuta će trajati posao?',
  price: 'Koju cenu nudite ili želite da dobijete ponude?',
  currency: 'Za ovaj zadatak koristi se {currency}. Koliki je iznos u toj valuti ili želite ponude?',
  priceBasis: 'Da li je cena ukupna, po osobi ili po satu za jednu osobu?',
  contact: 'Izostavite podatke za kontakt i linkove. Možete li da opišete samo posao?',
  review: 'Treba proveriti da li je ovaj posao dozvoljen. Šta tačno obuhvata?',
  block: 'Ne mogu da pomognem sa ovim zahtevom.',
  clarify: 'Šta želite da promenite ili dodate?',
  readyNeed: 'Proverite detalje zadatka. Još ništa nije objavljeno.',
  readyWorker: 'Proverite usluge. Dobijaćete i predloge za njihove uže vrste koje se dodaju kasnije. Navedite šta želite da izuzmete.',
}
export type Message = keyof typeof sr
type Messages = Record<Message, string>

const bs: Messages = {
  ...sr,
  specify: 'Kako se zove usluga? Dovoljan je kratak naziv posla.',
  capacity: 'Pružate li ovu uslugu privatno ili poslovno?',
  handoff: 'Kako predajete predmet? Napišite grad za ličnu predaju ili države za slanje.',
  locations: 'Gdje treba obaviti posao? Za početak je dovoljan grad ili naselje.',
  route: 'Odakle se polazi i gdje se stiže?',
  radius: 'Koliko kilometara od tog mjesta možete putovati? Izaberite od 1 do 500 km.',
  timeGap: 'Sat se tada pomjera unaprijed. Koje drugo vrijeme Vam odgovara?',
  timeAmbiguous: 'Taj sat se ponavlja. Napišite vrijeme s oznakom UTC ili izaberite drugo vrijeme.',
  price: 'Koju cijenu nudite ili želite da dobijete ponude?',
  priceBasis: 'Je li cijena ukupna, po osobi ili po satu za jednu osobu?',
  review: 'Treba provjeriti je li ovaj posao dozvoljen. Šta tačno obuhvata?',
  clarify: 'Šta želite promijeniti ili dodati?',
  readyNeed: 'Provjerite detalje zadatka. Još ništa nije objavljeno.',
  readyWorker: 'Provjerite usluge. Dobijat ćete i prijedloge za njihove uže vrste koje se dodaju kasnije. Navedite šta želite izuzeti.',
}

const hr: Messages = {
  ...bs,
  need: 'Što treba napraviti?',
  worker: 'Koje poslove želite raditi?',
  single: 'Koji od tih poslova želite prvi objaviti?',
  mode: 'Radi li se na terenu ili na daljinu?',
  modeConflict: 'Ovaj posao traži dolazak. Odgovara li Vam rad na terenu ili trebate drugu uslugu?',
  handoff: 'Kako predajete predmet? Napišite grad za osobnu predaju ili države za slanje.',
  handoffNeed: 'Šalje li se sve digitalno ili treba predati i predmet?',
  radius: 'Koliko kilometara od tog mjesta možete putovati? Odaberite od 1 do 500 km.',
  people: 'Koliko ljudi trebate? Možete navesti od 1 do 50.',
  time: 'Kada Vam odgovara? Navedite dan ili ostavite termin za dogovor.',
  timeEnd: 'Do koliko sati traje posao ili koliko će trajati?',
  price: 'Koju cijenu nudite ili želite primati ponude?',
  contact: 'Izostavite podatke za kontakt i poveznice. Možete li opisati samo posao?',
  review: 'Treba provjeriti je li ovaj posao dopušten. Što točno obuhvaća?',
  block: 'Ne mogu pomoći s ovim zahtjevom.',
  clarify: 'Što želite promijeniti ili dodati?',
  readyWorker: 'Provjerite usluge. Dobivat ćete i prijedloge za njihove uže vrste koje se dodaju poslije. Navedite što želite izuzeti.',
}

const en: Messages = {
  need: 'What do you need done?',
  worker: 'What work would you like to do?',
  specify: 'What is the service called? A short name is enough.',
  single: 'Which job would you like to post first?',
  mode: 'Will the work be done on site or remotely?',
  modeConflict: 'This service needs a visit. Would that work, or do you need a different service?',
  capacity: 'Will you provide this service as an individual or as a business?',
  handoff: 'Where will you exchange the item? Name a city for pickup or the countries for shipping.',
  handoffNeed: 'Can you send everything online, or do you need to hand over an item?',
  locations: 'Where should the work be done? A town or neighborhood is enough for now.',
  route: 'Where does the trip start and end?',
  areas: 'What town or neighborhood do you work in?',
  radius: 'How far can you travel from there? Choose between 1 and 500 km.',
  people: 'How many people do you need? Pick a number from 1 to 50.',
  time: 'When works for you? Give a date or leave the time open.',
  timeEnd: 'When does the work end, or how long will it take?',
  timeGap: 'The clocks move forward then. What other time works?',
  timeAmbiguous: 'This hour occurs twice. Include the UTC offset or choose another time.',
  past: 'That time has passed. When else would work?',
  duration: 'How many hours or minutes will the job take?',
  price: 'What price do you offer, or would you like to receive quotes?',
  currency: 'This job uses {currency}. What amount do you offer in that currency, or would you like quotes?',
  priceBasis: 'Is that the total, the price per person or the hourly rate for one person?',
  contact: 'Leave out links and contact details. Can you describe just the work?',
  review: 'We need to check whether this work is allowed. What exactly does it involve?',
  block: 'I can’t help with this request.',
  clarify: 'What would you like to change or add?',
  readyNeed: 'Check the job details. Nothing has been posted yet.',
  readyWorker: 'Check your services. Suggestions include more specific services added later. Tell me what you want to exclude.',
}

const sl: Messages = {
  need: 'Kaj je treba narediti?',
  worker: 'Katera dela želite opravljati?',
  specify: 'Kako se imenuje storitev? Dovolj je kratek naziv.',
  single: 'Katero delo želite objaviti najprej?',
  mode: 'Bo delo potekalo na terenu ali na daljavo?',
  modeConflict: 'Za to delo je potreben obisk. Vam to ustreza ali potrebujete drugo storitev?',
  capacity: 'Storitev ponujate zasebno ali kot podjetje?',
  handoff: 'Kako boste predali predmet? Navedite kraj za osebni prevzem ali države za pošiljanje.',
  handoffNeed: 'Lahko vse pošljete po spletu ali morate predati tudi predmet?',
  locations: 'Kje naj se opravi delo? Za zdaj zadošča mesto ali naselje.',
  route: 'Kje se pot začne in kje konča?',
  areas: 'V katerem mestu ali naselju delate?',
  radius: 'Kako daleč lahko potujete od tam? Izberite od 1 do 500 km.',
  people: 'Koliko ljudi potrebujete? Izberite število od 1 do 50.',
  time: 'Kdaj vam ustreza? Navedite dan ali pustite termin po dogovoru.',
  timeEnd: 'Kdaj se delo konča ali koliko časa bo trajalo?',
  timeGap: 'Takrat se ura premakne naprej. Kdaj drugič vam ustreza?',
  timeAmbiguous: 'Ta ura se ponovi. Dodajte časovni zamik glede na UTC ali izberite drugo uro.',
  past: 'Ta termin je že mimo. Kdaj drugič vam ustreza?',
  duration: 'Koliko ur ali minut bo delo trajalo?',
  price: 'Kakšno ceno ponujate ali želite prejeti ponudbe?',
  currency: 'Za to delo velja {currency}. Kolikšen je znesek v tej valuti ali želite ponudbe?',
  priceBasis: 'Je to skupna cena, cena na osebo ali urna postavka za eno osebo?',
  contact: 'Izpustite kontaktne podatke in povezave. Lahko opišete samo delo?',
  review: 'Preveriti moramo, ali je to delo dovoljeno. Kaj točno vključuje?',
  block: 'Pri tej zahtevi ne morem pomagati.',
  clarify: 'Kaj želite spremeniti ali dodati?',
  readyNeed: 'Preverite podatke o delu. Nič še ni objavljeno.',
  readyWorker: 'Preverite storitve. Predlogi bodo vključevali tudi podrobnejše storitve, dodane pozneje. Povejte, kaj želite izključiti.',
}

const mk: Messages = {
  need: 'Што треба да се направи?',
  worker: 'Кои работи сакате да ги вршите?',
  specify: 'Како се вика услугата? Доволен е краток назив.',
  single: 'Која работа сакате прво да ја објавите?',
  mode: 'Работата се врши на терен или на далечина?',
  modeConflict: 'За оваа работа е потребно доаѓање. Ви одговара ли тоа или Ви треба друга услуга?',
  capacity: 'Услугата ја нудите приватно или преку фирма?',
  handoff: 'Како ќе го предадете предметот? Наведете град за лично преземање или земји за испорака.',
  handoffNeed: 'Може ли сè да се испрати дигитално или треба да се предаде предмет?',
  locations: 'Каде треба да се заврши работата? Засега е доволен град или населба.',
  route: 'Од каде се тргнува и каде се пристигнува?',
  areas: 'Во кој град или населба работите?',
  radius: 'Колку далеку можете да патувате оттаму? Изберете од 1 до 500 км.',
  people: 'Колку луѓе Ви требаат? Наведете број од 1 до 50.',
  time: 'Кога Ви одговара? Наведете ден или оставете го терминот за договор.',
  timeEnd: 'До колку часот се работи или колку ќе трае работата?',
  timeGap: 'Тогаш часовникот се поместува напред. Кое друго време Ви одговара?',
  timeAmbiguous: 'Овој час се повторува. Додајте временско отстапување од UTC или изберете друго време.',
  past: 'Тој термин помина. Кога повторно Ви одговара?',
  duration: 'Колку часа или минути ќе трае работата?',
  price: 'Која цена ја нудите или сакате да добиете понуди?',
  currency: 'За оваа работа се користи {currency}. Колкав е износот или сакате понуди?',
  priceBasis: 'Дали цената е вкупна, по лице или по час за едно лице?',
  contact: 'Изоставете ги контактите и врските. Можете ли да ја опишете само работата?',
  review: 'Треба да провериме дали е дозволена оваа работа. Што точно опфаќа?',
  block: 'Не можам да помогнам со ова барање.',
  clarify: 'Што сакате да смените или додадете?',
  readyNeed: 'Проверете ги деталите. Сè уште ништо не е објавено.',
  readyWorker: 'Проверете ги услугите. Ќе добивате предлози и за потесни услуги додадени подоцна. Наведете што сакате да изземете.',
}

const sq: Messages = {
  need: 'Çfarë pune duhet bërë?',
  worker: 'Çfarë pune dëshironi të bëni?',
  specify: 'Si quhet shërbimi? Mjafton një emër i shkurtër.',
  single: 'Cilën punë dëshironi të publikoni të parën?',
  mode: 'Puna bëhet në terren apo në distancë?',
  modeConflict: 'Kjo punë kërkon praninë në vend. A ju përshtatet kjo apo kërkoni një shërbim tjetër?',
  capacity: 'E ofroni këtë shërbim si individ apo si biznes?',
  handoff: 'Si do ta dorëzoni objektin? Tregoni qytetin për dorëzim personal ose shtetet për dërgesën.',
  handoffNeed: 'Mund të dërgoni gjithçka në internet apo duhet të dorëzoni edhe një objekt?',
  locations: 'Ku duhet bërë puna? Për tani mjafton qyteti ose lagjja.',
  route: 'Ku nis dhe ku mbaron rruga?',
  areas: 'Në cilin qytet ose lagje punoni?',
  radius: 'Sa larg mund të udhëtoni prej aty? Zgjidhni nga 1 deri në 500 km.',
  people: 'Sa njerëz ju duhen? Zgjidhni një numër nga 1 deri në 50.',
  time: 'Kur ju përshtatet? Tregoni ditën ose lëreni orarin për marrëveshje.',
  timeEnd: 'Kur mbaron puna ose sa do të zgjasë?',
  timeGap: 'Ora lëviz përpara në atë çast. Cila orë tjetër ju përshtatet?',
  timeAmbiguous: 'Kjo orë përsëritet. Shtoni diferencën ndaj UTC ose zgjidhni një orë tjetër.',
  past: 'Ky orar ka kaluar. Kur tjetër ju përshtatet?',
  duration: 'Sa orë ose minuta do të zgjasë puna?',
  price: 'Çfarë çmimi ofroni apo dëshironi të merrni oferta?',
  currency: 'Për këtë punë përdoret {currency}. Sa ofroni në këtë monedhë apo dëshironi oferta?',
  priceBasis: 'Është çmimi i plotë, çmimi për person apo për orë për një person?',
  contact: 'Hiqni të dhënat e kontaktit dhe lidhjet. Mund të përshkruani vetëm punën?',
  review: 'Duhet të kontrollojmë nëse kjo punë lejohet. Çfarë përfshin saktësisht?',
  block: 'Nuk mund të ndihmoj me këtë kërkesë.',
  clarify: 'Çfarë dëshironi të ndryshoni ose të shtoni?',
  readyNeed: 'Kontrolloni hollësitë e punës. Ende nuk është publikuar asgjë.',
  readyWorker: 'Kontrolloni shërbimet. Do të merrni sugjerime edhe për llojet më të veçanta të shtuara më vonë. Tregoni çfarë dëshironi të përjashtoni.',
}

const cy = Object.fromEntries([...'abcčćdđefghijklmnoprsštuvzž'].map(
  (char, index) => [char, 'абцчћдђефгхијклмнопрсштувзж'[index]],
))
function cyrillic(value: string): string {
  return value.replace(/dž|lj|nj|[a-zčćšžđ]/gi, (part, index) => {
    if (value.slice(index, index + 3) === 'UTC' || value.slice(index - 1, index + 2) === 'UTC' || value.slice(index - 2, index + 1) === 'UTC') return part
    const out = ({ dž: 'џ', nj: 'њ', lj: 'љ' } as Record<string, string>)[part.toLowerCase()] ?? cy[part.toLowerCase()] ?? part
    return part[0] === part[0]?.toUpperCase() ? out.toUpperCase() : out
  })
}

export function message(language: string, code: Message, currency: string): string {
  const lang = isLanguage(language) ? language : 'sr-Latn'
  const strings = { 'sr-Latn': sr, 'sr-Cyrl': sr, en, sl, mk, sq, hr, bs }[lang]
  const text = strings[code]
  const localized = lang === 'sr-Cyrl'
    ? text.split('{currency}').map(cyrillic).join('{currency}')
    : text
  return localized.replace('{currency}', currency)
}
