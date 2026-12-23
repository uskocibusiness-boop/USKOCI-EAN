import assert from 'node:assert/strict'
import test from 'node:test'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { base, contextOf, respond, task as readyTask } from './dialogue.mts'
import { privacyReason, scrubInterviewText, scrubPublicText } from '../../supabase/functions/_shared/moderation/privacy.ts'
import { checkPublicText } from '../../supabase/functions/_shared/moderation/policy.ts'

const enabled = { role:'NEED', locationAllowed:true } as const
const address = 'Ulica Izmišljena 123'
const task = 'Treba mi moler u Novom Sadu'

test('counts and carrying conditions survive manual input, history and a model-authored description',async()=>{
  for (const text of [
    'Prevoz dve kutije na dve adrese u Novom Sadu','Превоз две кутије на две адресе у Новом Саду.',
    'dve adrese','Prevoz sa pet adresa po 2 kutije.','Dostava na više adresa za 2 osobe.',
    'Pomoć oko iznošenja sa 4. sprata','Прва адреса је на 4. спрату без лифта.',
    'Iznošenje sa 4. sprata bez lifta i unošenje na 2. sprat.','Prevoz kutija sa 4. sprata zgrade na 2. sprat.',
    'Količina 2 kutije','Висина 3 метра','Broj spratova 4','Količina 2 komada',
  ]) {
    const ctx=contextOf(modelRequest({...base,text,history:[{role:'user',text}]}).request)
    assert.equal(ctx.text,text,text)
    assert.equal(ctx.history[0]?.text,text,text)
    assert.deepEqual(scrubInterviewText(text,enabled),{text,removed:[]},text)
    assert.equal(checkPublicText(text).reason,'OK',text)
    const result=await respond({...readyTask,description:text},{text})
    assert.equal(result.facts.description,text)
  }
})

test('manual route counts cannot conceal a name, an address, a number or a private note',()=>{
  for(const text of [
    'Dve adrese u Ulici Izmišljenoj','Dve adrese u Novom Sadu, Ulica Izmišljena 17',
    'Ulica Izmišljena na dve adrese','Измишљена 17 на две адресе','Testne 19 na dve adrese',
    'Primer Primerić na dve adrese','Šifra je probna za dve adrese','Ulaz B na dve adrese',
    'Dve adrese u Novom Sadu, pozovite 060 123 4567','Stan 8 na 4. spratu bez lifta',
    'Prevoz iz Ulice Izmišljene do 4. sprata i na 2. sprat.','Količina 2 kutije, kontakt@example.invalid',
  ]) {
    const reduced=scrubInterviewText(text)
    assert.ok(reduced.removed.length,text)
    assert.doesNotMatch(reduced.text,/Izmiš|Измиш|Testne|Primer|Šifra|Ulaz B|060|Stan 8|@/i,text)
  }
})

test('a technical error number and the duration of material for a platform are not a private address or a contact',async()=>{
  for (const text of [
    'Otklanjanje greške 404 na kontakt stranici','greška 404','Грешка 404 на контакт страници.',
    'Montaža videa za Instagram sa 40 min materijala','Montaža videa za Instagram na osnovu 40 min materijala',
    'Montaža za Instagram od 40 min materijala na 30 sekundi.','Монтажа за Инстаграм на основу 40 минута материјала.',
  ]) {
    assert.deepEqual(scrubInterviewText(text),{text,removed:[]},text)
    assert.deepEqual(scrubInterviewText(text,enabled),{text,removed:[]},text)
    assert.equal(checkPublicText(text).reason,'OK',text)
    const result=await respond({...readyTask,title:text,description:text},{text})
    assert.equal(result.facts.title,text)
    assert.equal(result.facts.description,text)
  }
})

test('an unrelated preposition never turns an explicit platform destination into a contact',async()=>{
  const source='Imamo 40 minuta snimaka treninga sa dva telefona. Treba napraviti kratak isečak za Instagram do jednog minuta.'
  for (const text of [
    source, source+' Trebaju titlovi na srpskom i naziv na kraju.',
    'Treba mi verzija za Instagram. Na početku hoću kadar terena sa tribine, na kraju naš logo. Titlovi na srpskom, bez muzike. Uračunajte jednu ispravku.',
    'Od 40 minuta video-materijala napraviti kratak isečak za Instagram do jednog minuta sa titlovima na srpskom i nazivom na kraju.',
    'На видео-материјал додати назив, ово је за Инстаграм.',
    'Priprema audio-vizuelnog sadržaja za Facebook. Na kraju treba dodati naziv.',
    'Treba napraviti kratak isečak do jednog minuta. Trebaju titlovi na srpskom i naziv na kraju.',
    'Isečak za Instagram do jednog minuta sa titlovima na srpskom i nazivom na kraju.',
    'Titlovi na srpskom i naziv na kraju za Instagram.',
    'За Инстаграм са титловима на српском и именом на крају.',
    'Potrebni su titlovi na srpskom. Montaža za Instagram, do jednog minuta.',
    'Snimak za Instagram i Facebook sa natpisom na početku.',
    'A short video for Instagram with subtitles on screen at the end.',
    'Text on screen for Facebook. Add the logo at the end.',
    'Instagram Reels sa titlovima na srpskom',
    'Format 9:16. Kačim na svoj kanal','Video za Instagram. Format 9:16. Kačim na svoj kanal.',
    'za Instagram (45 sekundi)','treba video za objavu na Instagramu, sa titlovima na srpskom',
    'Video za Instagram uspravnog formata sa titlovima na srpskom.',
    'Montaža videa za Instagram. Naslov: proba. Dodaj moj logo na kraju.',
    'Усправан исечак за Инстаграм, формат 9:16. Једна мања корекција.',
    'Od 40 minuta snimaka sa dva telefona napraviti isečak za Instagram do jednog minuta. Uspravno, 9:16, sa titlovima na srpskom i bez muzike.',
  ]) {
    assert.deepEqual(scrubInterviewText(text),{text,removed:[]},text)
    assert.deepEqual(scrubInterviewText(text,enabled),{text,removed:[]},text)
    assert.equal(checkPublicText(text).reason,'OK',text)
    const result=await respond({...readyTask,description:text},{text})
    assert.equal(result.facts.description,text)
  }
})

test('a private draft may quote a contact while the public text check remains independent',async()=>{
  for(const text of [
    'Na Instagram','Na Instagram probni','On Instagram','At Facebook','Na IG ime.prezime',
    'Za Instagram. Pišite na moj nalog.','Za Instagram. Moj nalog je primer.',
    'Za Instagram. Javite mi se na primer.', 'За Инстаграм. Јавите се на ИГ пример.',
    'Za Instagram. Pišite na primer.','Za Instagram. Korisničko ime primer na kraju.',
    'Za Instagram na primer','Za Instagram na probni-korisnik','Za Instagram na ime.prezime',
    'Za Instagram. Na probni-korisnik.','Za Instagram. Pišite na probni-korisnik.',
    'Za Instagram. Nalog je probni-korisnik na mreži.','Na Instagram probni-korisnik',
    'Montaža za Instagram primer123 na srpskom','Za Instagram na 30 sekundi. Profil je primer123.',
    'Montaža za Instagram. Na IG primer.','Montaža za Instagram. IG:primer',
    'For Instagram. Reach me at testuser.','For Instagram. Write to me on Facebook.',
    'Za Instagram do jednog minuta, na kraju @primer','Za Instagram. Javite se na 060 123 4567.',
    'za objavu na Instagram, zapratite me tu','Instagram : username',
    'Za objavu na Instagramu, zapratite me tu','на Инстаграму пробни_налог',
    'Za Instagram. Dodajte me na probni','Za Instagram. Nadimak primer.',
    'Instagram/izmisljeni_primer','Instagram.izmisljeni_primer','Za Instagram ime.prezime sa titlovima',
    'Za Instagram. Na izmisljeni_123.','Za Instagram. Korisničko ime je probni.',
    'Za Instagram. Profil probni.','Za Instagram probni','Za Instagram 12345',
    'Video 9:16 za Instagram. IG:probni','Za Instagram. Format: 9:16. Moj nalog je probni.',
  ]) {
    assert.equal(privacyReason(text),'CONTACT',text)
    assert.equal(checkPublicText(text).reason,'CONTACT',text)
    const draft=await respond({...readyTask,description:text},{text})
    assert.equal(draft.facts.description,text)
  }
})

test('measurement exceptions cannot hide a street, a unit, a contact or a second social account',()=>{
  for(const text of [
    'Ulica Greška 404','Адреса Грешка 404','Ulica Visina 3 metra','Bulevar Količina 2 kutije',
    'Greška 404a','Greška 404/3','Mihajla Pupina 25 kutija','Količina 2 kutije, Ulica Izmišljena 18',
    'Broj spratova 4, stan 13','Prevoz na više adresa za 2 osobe, stan 14',
    'Prva adresa je na 4. spratu. Ulaz 3.','Prevoz sa adrese Ulica Izmišljena 17 na 4. sprat',
  ]) assert.equal(privacyReason(text),'PRIVATE_ADDRESS',text)
  for(const text of [
    'Montaža za Instagram na 30 sekundi, javite se na IG primer','Za Instagram primer123 na 30 sekundi',
    'Montaža za Instagram na 30 sekundi, Instagram: primer','Za Instagram od 40 min na 30 sekundi, piši mi',
    'Montaža za Instagram na 30 sekundi, @primer','Za Instagram od 40 min na 30 sekundi, 060 123 4567',
    'Greška 404 na kontakt stranici primer@example.invalid',
  ]) assert.equal(privacyReason(text),'CONTACT',text)
})

test('floor and lift conditions survive a direct answer with or without map consent', () => {
  for (const text of [
    '4. sprat bez lifta.', 'Četvrti sprat, nema lifta.', 'Treba mi selidba na 4. sprat bez lifta.',
    'На четвртом спрату са лифтом.', '3. спрат, лифт не ради.', 'Sprat 4 bez lifta.',
  ]) {
    for (const policy of [enabled,{role:'NEED',locationAllowed:false},undefined] as const) {
      assert.deepEqual(scrubInterviewText(text,policy),{text,removed:[]},text)
    }
  }
  const complete = 'Treba mi selidba u Novom Sadu, četvrti sprat bez lifta, dve fotelje i krevet.'
  assert.deepEqual(scrubInterviewText(complete,enabled),{text:complete,removed:[]})
})

test('the carrying detail does not authorize private information about the person or the entry', () => {
  const floor = '4. спрат без лифта'
  for (const detail of ['stan 14', 'улаз Б', 'код за лифт 1234', 'шифра за улаз 3322',
    'име на вратима Пример', 'позовите 060 123 4567', 'primer@example.invalid']) {
    const input = [address,floor,detail].join(', ')
    assert.equal(scrubInterviewText(input,enabled).text,address+', '+floor,detail)
    assert.equal(scrubInterviewText(input).text,floor,detail)
  }
  assert.equal(scrubInterviewText('Stan 4. sprat bez lifta.',enabled).text,'')
})

test('a generic task address question is private to the assistant context', () => {
  for (const text of ['Koja je tačna adresa?', 'Na kojoj tačnoj adresi se radi?',
    'На којој тачној адреси се ради?', 'Која је тачна адреса задатка?',
    'Na kojoj adresi je utovar? Ako ne znate tačnu adresu, dovoljan je obližnji orijentir.',
    'Možete li mi reći tačnu adresu ili bliži orijentir u Novom Sadu?',
    'Navedite tačnu adresu održavanja časa, ako je već znate.',
    'Коју тачну адресу или оријентир можемо да користимо за место утовара?',
    'Na kojoj ulici je zgrada? Odgovara li Vam da unesete tačnu adresu?']) {
    assert.equal(privacyReason(text,'assistant'),undefined,text)
    assert.equal(privacyReason(text),'PRIVATE_ADDRESS',text)
    assert.equal(checkPublicText(text).decision,'BLOCK')
  }
})

test('the strict location classifier still detects addresses and coordinates for restricted uses', () => {
  for (const value of [address,'Улица Измишљена 123', 'Bulevar Evrope 48','45.12345, 20.12345']) {
    assert.equal(privacyReason('Koja je tačna adresa? Da li je to '+value+'?','assistant'),'PRIVATE_ADDRESS')
  }
})

test('the separate sensitive-data classifier remains strict about access details', () => {
  for (const text of ['Koja je šifra za ulaz na mapi?', 'Koji je ulaz?', 'Који је код за лифт?',
    'Koja je tačna adresa i broj stana?', 'Koja je tačna adresa? Pošaljite broj telefona.',
    'Na kojoj tačnoj adresi se radi? Koji je vaš kontakt?', 'Na mapi pogledajte primer@example.invalid.',
    'Tačna adresa je Ulica Izmišljena 123.', 'Možete li navesti tačnu adresu i šifru interfona?',
    'Pošaljite mi telefon i tačnu adresu.', 'Koja je tačna adresa? Kod za vrata?']) {
    assert.ok(privacyReason(text,'assistant'),text)
  }
})

test('Gemini may explain contact privacy without asking for or disclosing contact data', () => {
  for (const text of [
    'Broj telefona se radi privatnosti ne objavljuje. Možete razgovarati u Porukama.',
    'Не могу да додам телефонски број у опис.',
    'Your phone number is not shown in the listing.',
  ]) {
    assert.equal(privacyReason(text,'assistant'),undefined,text)
    assert.equal(privacyReason(text,'public'),'CONTACT',text)
  }
  for (const text of [
    'Pošaljite nam broj telefona.', 'Navedite Vaš telefonski broj.',
    'Radi privatnosti navedite Vaš telefonski broj.', 'Ne objavljujemo kontakt. Broj telefona?',
    'Broj telefona se ne objavljuje. Može li Vaš telefonski broj?',
    'Broj telefona?', 'Mogu li dobiti Vaš broj telefona?', 'Koji je broj telefona?',
    'Broj telefona ne ide u opis. Pozovite me.', 'Vaš broj telefona je 0601234567.',
    'Ne možemo objaviti broj telefona. Pošaljite ga na primer@example.invalid.',
    'Nećemo objaviti broj telefona. Ostavi kontakt.',
    'Broj telefona je privatan, javite mi se na WhatsApp.',
  ]) assert.equal(privacyReason(text,'assistant'),'CONTACT',text)
})

test('only a location-enabled task can supply addresses to the lookup helper', () => {
  for (const text of [address, task+', '+address, address+', Novi Sad',
    'Треба ми молер у Новом Саду, Улица Измишљена 123, сутра.', 'Kralja Petra 15', 'Izmišljena 123']) {
    assert.deepEqual(scrubInterviewText(text,enabled),{text,removed:[]})
    for (const policy of [undefined,{role:'NEED',locationAllowed:false},{role:'WORKER',locationAllowed:true}] as const) {
      const result = scrubInterviewText(text,policy)
      assert.doesNotMatch(result.text,/Izmiš|Измиш|Petra|123|15/)
      assert.ok(result.removed.includes('PRIVATE_ADDRESS'))
    }
  }
  const inflected = task+' u Ulici Izmišljenoj 123'
  assert.deepEqual(scrubInterviewText(inflected,enabled),{text:inflected,removed:[]})
})

test('consented natural requests reach Gemini verbatim in any order', () => {
  for (const text of [
    task+', '+address+', 80 m², sutra u 17h, 30.000 din',
    'Zdravo, treba mi krečenje stana od 45 kvadrata, '+address,
    'Ulica Prva 12, do petka u 17:30. Treba obraditi oko 12,5 m² za 15.000 dinara.',
    'До 30.000 динара за 45 м², сутра од 17 до 19 ч, Улица Измишљена 123 у Новом Саду.',
    '80m2 treba srediti u Ulici Izmišljenoj 4, mogu 25/12/2026. od 9 do 13.',
    'Ulica 27. marta 4 u Beogradu, 25.12.2026. u 10:00, do 5.000 RSD.',
    'Da li neko može da popravi interfon u Ulici Prvoj 2?',
    'Treba mi majstor za kontakt na utičnici u Ulici Prvoj 12.',
    'Treba mi prevoz od Ulice Izmišljene 8 do Ulice Primerne 5 u Novom Sadu',
    'Od Ulice Prve do Bulevara drugog, 2 kutije, u 15h, 1.000 RSD.',
    'Улица Прва 12, Улица Друга 3, после 18 сати, цена по договору.',
    'Ulica Izmišljena', 'Ulica Izmišljena bez broja', 'Bulevar oslobođenja', 'Kod SPENS-a.', '12', 'broj 12',
  ]) {
    assert.deepEqual(scrubInterviewText(text,enabled),{text,removed:[]},text)
    assert.equal(contextOf(modelRequest({...base,...enabled,requestId:'turn',text}).request).text,text)
  }
})

test('a location lookup never authorizes a contact, credential or flat for the geocoder', () => {
  const first = 'Od Ulice Prve 2 do Ulice Druge 4'
  const last = 'oko 12,5 m², do petka u 17:30, do 15.000 dinara.'
  for (const detail of [
    'stan 5, interfon Primer', 'šifra za ulaz 2233', 'lozinka, Primer123',
    'na vratima ime Primer', 'Marko Primerić', 'код за зграду 2489', 'зовем се Пример',
    'kod na interfonu 1234', '2345# šifra od vrata', 'PIN 4567', 'šifra, 1, 2, 3, 4',
    'ključ se nalazi pod saksijom', 'врата су откључана', 'na vratima je Primer Ivić',
    '060, 123, 4567', 'pozovi 060 123 4567', 'kontakt@example.invalid', '44.8192, 20.4071',
  ]) {
    const result = scrubInterviewText(first+', '+detail+', '+last,enabled)
    assert.equal(result.text,first+', '+last,detail)
    assert.ok(result.removed.length)
  }
  for (const text of ['Ulica Izmišljena', 'Bulevar oslobođenja', first]) {
    for (const policy of [undefined,{role:'NEED',locationAllowed:false},{role:'WORKER',locationAllowed:true}] as const) {
      const result = scrubInterviewText(text,policy)
      assert.doesNotMatch(result.text,/Ulic|Bulevar|Prve|Druge/)
      assert.ok(result.removed.includes('PRIVATE_ADDRESS'))
    }
  }
})

test('a separated request, town and safe time survive a private address without permission', () => {
  const input = task+', Ulica Izmisljena 9999, sutra.'
  assert.deepEqual(scrubInterviewText(input),{text:task+', sutra.',removed:['PRIVATE_ADDRESS']})
  assert.equal(scrubInterviewText('Треба ми молер у Новом Саду, Улица Измишљена 123, сутра.').text,
    'Треба ми молер у Новом Саду, сутра.')
  assert.equal(scrubInterviewText('Treba mi osoba Ime Prezime u Novom Sadu, '+address).text,'')
  assert.equal(scrubInterviewText('Treba mi pomoć kod stanara, '+address).text,'')
})

test('the geocoder copy excludes access details, identities, contacts and unrelated numbers', () => {
  for (const detail of [
    'ulaz 4, stan 8, interfon Primer', 'šifra 4321, sprat 2', 'zvono Primer, ključ je ispod otirača',
    'код за улаз 0012, стан 9', 'Ime Prezime, pozovi 060 111 2233', 'kontakt@example.invalid',
    'https://example.invalid', 'Instagram @primer', 'telefon 06, 123, 45, 678',
    'lozinka je probna', 'JMBG 0000000000000', '44.000123, 20.000456',
  ]) {
    const result = scrubInterviewText(task+', '+address+', '+detail+', sutra.',enabled)
    assert.equal(result.text,task+', '+address+', sutra.')
    assert.ok(result.removed.length > 0)
  }
  assert.equal(scrubInterviewText(address+' ulaz 4, interfon Primer',enabled).text,address)
  for (const text of ['Ulica Izmišljena 0601234567','Ulica Izmišljena 123 4567','Ulica Izmišljena 123/4',
    'Ulaz 8, stan 2', 'Ključ je ispod otirača', 'Ulica šifra 123', 'Lozinka je '+address]) {
    assert.equal(scrubInterviewText(text,enabled).text,'')
  }
})

test('ordinary text stays intact and the private exception cannot approve a public address', () => {
  for (const text of ['Treba mi pomoć u Nišu.', 'Dve sobe, cena je 125000 RSD.', 'Radim na daljinu.']) {
    assert.deepEqual(scrubInterviewText(text,enabled),{text,removed:[]})
  }
  assert.deepEqual(scrubInterviewText('Imam dvorište. Javite se na kontakt@example.invalid.',enabled),
    {text:'Imam dvorište.',removed:['CONTACT']})
  const value = task+', '+address
  assert.equal(privacyReason(value),'PRIVATE_ADDRESS')
  assert.equal(checkPublicText(value).decision,'BLOCK')
  assert.deepEqual(scrubPublicText(value),{text:'',removed:['PRIVATE_ADDRESS']})
})

test('a visit without a street keeps the actual worker statement and its exceptions in current and past input',()=>{
  for (const text of [
    'Bavim se samo gletovanjem u Novom Sadu. Dolazim na adresu, radim kao fizičko lice privatno.',
    'Kao preduzetnik radim sve molerske poslove na teritoriji cele Srbije, dolazim na adresu. Izuzetak je gletovanje, to ne prihvatam.',
    'Долазим на адресу клијента, радим приватно.',
    'Dolazimo na dogovorenu adresu.',
    'Čistim kancelarije na adresi klijenta. Radim privatno.',
    'Privatno popravljam telefone na adresi korisnika u Novom Sadu, van delatnosti. Imam svoj alat.',
    'Možeš li da mi napišeš kratak opis, bez telefona i adrese?',
    'Нека буде кратко и без адресе и телефона.',
    'Radim kao trgovac na vašoj adresi u Beogradu i montiram nameštaj.',
    'Radim na dogovorenoj adresi u Nišu i donosim alat.',
    'На вашој адреси у Новом Саду. Радим као трговац.',
    'Dolazim na adresu, a vikendom sam slobodna.',
    'Долазим на адресу, али не радим недељом.',
    'Molim vas, dajte predlog bez telefona. Sačekajte potvrdu.',
    'Popravljam šporete na adresi u Kragujevcu. Bez opisa, molim.',
    'Долазимо на адресу у Новом Саду.',
    'Dolazim na adresu u Nišu da čuvam kućne ljubimce.',
    'Radim na adresi kod stranke.',
    'Servisiram bicikle. Radim na adresi kod stranke. U opis dodaj da radim vikendom.',
    'Долазимо на адресу купца. Располажемо сопственим превозом.',
    'Dolazim na adresu kupca u Novom Sadu.',
    'Radim na adresi mojih klijenata u Beogradu.',
    'Kao trgovac radim na adresi klijenta u Nišu. Imam svoj alat.',
    'Ugradnja na vašoj lokaciji. Dolazim na dogovorenu adresu u Šapcu.',
  ]) {
    const request=modelRequest({...base,text,role:'WORKER',history:[{role:'user',text}]}).request
    const ctx=contextOf(request)
    assert.equal(ctx.text,text)
    assert.equal(ctx.redacted,undefined)
    assert.equal(ctx.history[0]?.text,text)
    assert.equal(ctx.locationAllowed,false)
  }
})

test('a generic visit does not exempt a street, contact or access detail in restricted copies',()=>{
  for(const suffix of [
    ' Ulica Izmišljena 17.', ', Izmišljena 17.', ', Kralja Petra.', ', ulaz 3, stan 12.',
    '. Šifra ulaza je 3456.', ', radim privatno, Ulica Izmišljena.', ', radim privatno, tel. 0601234567',
    ' u Kralja Petra.', ' u Nišu, Kralja Petra.', ' klijenta u Nišu. Ulica Izmišljena.',
    ' kupca u Novom Sadu da preuzmem paket u Ulici Izmišljena 8.',
    ' kod stranke, Kralja Petra.', ' kupca. Ulica Izmišljena 16.', ' klijenta. Interfon Test.',
    ' kod stranke u Nišu, Kralja Petra.', ' kupca u Nišu. Interfon Test.',
    ' u Novom Sadu 17.', ' u Nišu. Šifra ulaza je 3456.', ' u Nišu. Tel 0601234567',
    ' klijenta: Izmišljena 17.', ', radim privatno. Interfon Test.',
  ]) {
    const text='Dolazim na adresu'+suffix
    for(const context of [undefined,{role:'NEED',locationAllowed:false} as const,{role:'WORKER',locationAllowed:true} as const]) {
      const safe=scrubInterviewText(text,context)
      assert.ok(safe.removed.length,text)
      assert.doesNotMatch(safe.text,/Izmišljena|Kralja|stan 12|ulaz 3|3456|0601234567|Interfon Test|Sadu 17/)
    }
  }
})

test('a private profile conversation keeps the words of both speakers without enabling a map lookup',()=>{
  for (const text of [
    'Radim na vašoj adresi u Novom Sadu i dolazim u Ulicu Primer.',
    'Radim na dogovorenoj adresi u Nišu i dolazim na Trg Primer.',
    'Radim na vašoj adresi u Kralja Petra i donosim alat.',
    'Radim na vašoj adresi u Nišu, Kralja Petra.',
    'Bez adrese. Dolazim na adresu klijenta u Nišu, Kralja Petra.',
    'Bez adrese i telefona. Ulica Primer 17.',
    'Dolazim na adresu, a šifra za vrata je 3141.',
    'Dolazim na adresu, ali me pozovite na 0601234567.',
    'Dajte predlog bez telefona, pa mi pošaljite vaš broj telefona.',
    'Dajte predlog bez telefona. Zovite me na 0601234567.',
    'Dajte predlog bez telefona. Pošaljite mi kontakt.',
  ]) {
    const reply='Razumem. Da li želite da menjate i područje rada?'
    const request=modelRequest({...base,text,role:'WORKER',history:[{role:'user',text},{role:'assistant',text:reply}]}).request
    const ctx=contextOf(request)
    assert.equal(ctx.text,text)
    assert.equal(ctx.redacted,undefined)
    assert.equal(ctx.locationAllowed,false)
    assert.deepEqual(ctx.history,[{role:'user',text},{role:'assistant',text:reply}])
    assert.ok(!JSON.stringify(request.systemInstruction).includes(text))
  }
})

test('a contact is input, never a server instruction, schema change or omission',()=>{
  for (const role of ['NEED','WORKER'] as const) {
    const email='pomoc@primer.invalid'
    const current=modelRequest({...base,role,text:email}).request
    const normal=modelRequest({...base,role,text:'Dobar dan'}).request
    const input=contextOf(current)
    assert.equal(input.text,email)
    assert.equal(input.redacted,undefined)
    assert.equal(input.currentTopic,undefined)
    assert.deepEqual(current.systemInstruction,normal.systemInstruction)
    assert.deepEqual(current.generationConfig,normal.generationConfig)
    assert.ok(!JSON.stringify(current.systemInstruction).includes(email))
    const history=[{role:'user' as const,text:email},
      {role:'assistant' as const,text:'Broj telefona se ne objavljuje. Možete koristiti Poruke.'}]
    const follow=modelRequest({...base,role,text:'Može, nastavimo.',history}).request
    assert.deepEqual(contextOf(follow).history,history)
    assert.deepEqual(follow.systemInstruction,normal.systemInstruction)
    assert.deepEqual(follow.generationConfig,normal.generationConfig)
  }
})

test('a private address or contact does not set the topic or grant a lookup',()=>{
  for (const text of [address,'Imam svoj alat. Kontakt: pomoc@primer.invalid.']) {
    const ctx=contextOf(modelRequest({...base,role:'WORKER',text}).request)
    assert.equal(ctx.text,text)
    assert.equal(ctx.currentTopic,undefined)
    assert.equal(ctx.locationAllowed,false)
  }
  const taskInput={...base,text:address,requestId:'task'}
  const approved=contextOf(modelRequest({...taskInput,locationAllowed:true}).request)
  const manual=contextOf(modelRequest({...taskInput,locationAllowed:false}).request)
  assert.equal(approved.text,address)
  assert.equal(approved.redacted,undefined)
  assert.equal(manual.text,address)
  assert.equal(manual.locationAllowed,false)
  assert.equal(manual.redacted,undefined)
})

test('words about the job cannot erase a whole turn even without automatic place search',()=>{
  for(const text of ['Potreban mi je neko da montira zvono za vrata, imam alat.',
    'Treba fotografisati ulaz zgrade za katalog.','Može li neko da postavi interfon?',
    'Montaža televizora na drugi sprat, nema lifta, 3 osobe, imam bušilicu.',
    'Pitanje je da li ćete objaviti adresu, cena je 1500 din po satu.']){
    for(const role of ['NEED','WORKER'] as const){
      const history=[{role:'user' as const,text},{role:'assistant' as const,text:'Da li ste mislili na ulaz u zgradu?'}]
      const ctx=contextOf(modelRequest({...base,text,role,history,locationAllowed:false}).request)
      assert.equal(ctx.text,text)
      assert.deepEqual(ctx.history,history)
      assert.equal(ctx.locationAllowed,false)
    }
  }
})

test('a contact question without a number is preserved in both roles without inferring a new topic',()=>{
  for (const role of ['NEED','WORKER'] as const) {
    const text='Da li da ostavim kontakt u opisu ili da se čujemo ovde?'
    const request=modelRequest({...base,role,text}).request
    const input=contextOf(request)
    assert.equal(input.text,text)
    assert.equal(input.redacted,undefined)
    assert.ok(!('currentTopic' in input))
    const schema=request.generationConfig.responseJsonSchema as {properties:{reply:{description:string;anyOf?:{description:string}[]}}}
    assert.deepEqual(input.messagesBeforeSelection,{
      user:role==='NEED'?'autor zadatka':'kandidat',
      when:'odmah po prijavi, bez čekanja na izbor',
      starts:'isključivo autor zadatka iz prijave',
      candidate:'tek odgovara autoru',
    })
    assert.equal(input.known.messagesBeforeSelection,undefined)
    assert.match(schema.properties.reply.anyOf?.[0]?.description??schema.properties.reply.description,/messagesBeforeSelection/)
    const alternate=modelRequest({...base,role,text:'Kontakt: korisnik@primer.invalid'}).request
    assert.deepEqual(contextOf(alternate).messagesBeforeSelection,input.messagesBeforeSelection)
    assert.equal(contextOf(alternate).text,'Kontakt: korisnik@primer.invalid')
    assert.deepEqual(alternate.generationConfig,request.generationConfig)
  }
})
