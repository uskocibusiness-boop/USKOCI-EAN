import type { Language } from '../region/markets.ts'
import { cyrillic } from './normalize.ts'
import type { PublicReason } from './types.ts'

type Replies = Record<PublicReason,string>

const sr: Replies = {
  OK: 'Tekst je prošao proveru.',
  INVALID_TEXT: 'Proverite tekst i uklonite nedozvoljene znakove.',
  CONTACT: 'Uklonite kontakt podatke i linkove iz javnog teksta.',
  PRIVATE_ADDRESS: 'Izostavite tačnu adresu i podatke za ulazak. Dovoljno je mesto ili naselje.',
  PRIVATE_DATA: 'Uklonite lične podatke, brojeve dokumenata i podatke za plaćanje.',
  THREAT: 'Pretnje nisu dozvoljene. Opišite šta se dogodilo bez pretnji.',
  ABUSE: 'Izostavite uvrede i diskriminaciju. Opišite konkretno iskustvo.',
  UNSAFE: 'Sadržaj koji može ugroziti druge ne može se javno prikazati.',
  REGULATED: 'Za ovu vrstu posla potrebna je dodatna provera.',
  TERMS_CHANGE: 'Odgovor menja uslove zadatka. Uskladite ga sa objavom ili prvo promenite sam zadatak.',
  TERMS_UNCLEAR: 'Nije jasno da li se uslovi menjaju. Odgovorite u skladu sa objavljenim zadatkom.',
  CONTEXT: 'Navedite samo detalje koji se odnose na posao.',
  UNCONFIRMED: 'Provera nije završena. Tekst nije objavljen.',
}
const bs: Replies = {
  ...sr,
  OK: 'Tekst je prošao provjeru.',
  INVALID_TEXT: 'Provjerite tekst i uklonite nedozvoljene znakove.',
  PRIVATE_ADDRESS: 'Izostavite tačnu adresu i podatke za ulazak. Dovoljno je mjesto ili naselje.',
  THREAT: 'Prijetnje nisu dozvoljene. Opišite šta se dogodilo bez prijetnji.',
  REGULATED: 'Za ovu vrstu posla potrebna je dodatna provjera.',
  TERMS_CHANGE: 'Odgovor mijenja uslove zadatka. Uskladite ga s objavom ili prvo promijenite sam zadatak.',
  TERMS_UNCLEAR: 'Nije jasno mijenjaju li se uslovi. Odgovorite u skladu s objavljenim zadatkom.',
  UNCONFIRMED: 'Provjera nije završena. Tekst nije objavljen.',
}
const hr: Replies = {
  ...bs,
  INVALID_TEXT: 'Provjerite tekst i uklonite nedopuštene znakove.',
  CONTACT: 'Uklonite podatke za kontakt i poveznice iz javnog teksta.',
  PRIVATE_ADDRESS: 'Izostavite točnu adresu i podatke za ulazak. Dovoljno je mjesto ili naselje.',
  PRIVATE_DATA: 'Uklonite osobne podatke, brojeve dokumenata i podatke za plaćanje.',
  THREAT: 'Prijetnje nisu dopuštene. Opišite što se dogodilo bez prijetnji.',
  TERMS_CHANGE: 'Odgovor mijenja uvjete zadatka. Uskladite ga s objavom ili prvo promijenite sam zadatak.',
  TERMS_UNCLEAR: 'Nije jasno mijenjaju li se uvjeti. Odgovorite u skladu s objavljenim zadatkom.',
}
const sl: Replies = {
  OK: 'Besedilo je prestalo preverjanje.',
  INVALID_TEXT: 'Preverite besedilo in odstranite nedovoljene znake.',
  CONTACT: 'Iz javnega besedila odstranite kontaktne podatke in povezave.',
  PRIVATE_ADDRESS: 'Izpustite točen naslov in podatke za vstop. Zadošča kraj ali naselje.',
  PRIVATE_DATA: 'Odstranite osebne podatke, številke dokumentov in podatke o plačilu.',
  THREAT: 'Grožnje niso dovoljene. Opišite dogodek brez groženj.',
  ABUSE: 'Izpustite žalitve in diskriminacijo. Opišite konkretno izkušnjo.',
  UNSAFE: 'Vsebine, ki lahko ogrozi druge, ni mogoče javno prikazati.',
  REGULATED: 'Za to vrsto dela je potrebno dodatno preverjanje.',
  TERMS_CHANGE: 'Odgovor spreminja pogoje. Uskladite ga z objavo ali najprej spremenite nalogo.',
  TERMS_UNCLEAR: 'Ni jasno, ali se pogoji spreminjajo. Odgovorite v skladu z objavljeno nalogo.',
  CONTEXT: 'Navedite le podatke, povezane z delom.',
  UNCONFIRMED: 'Preverjanje ni končano. Besedilo ni objavljeno.',
}
const mk: Replies = {
  OK: 'Текстот ја помина проверката.',
  INVALID_TEXT: 'Проверете го текстот и отстранете ги недозволените знаци.',
  CONTACT: 'Отстранете ги податоците за контакт и врските од јавниот текст.',
  PRIVATE_ADDRESS: 'Изоставете ја точната адреса и податоците за влез. Доволно е место или населба.',
  PRIVATE_DATA: 'Отстранете ги личните податоци, броевите на документи и податоците за плаќање.',
  THREAT: 'Заканите не се дозволени. Опишете што се случило без закани.',
  ABUSE: 'Изоставете ги навредите и дискриминацијата. Опишете го конкретното искуство.',
  UNSAFE: 'Содржина што ги загрозува другите не може да се прикаже јавно.',
  REGULATED: 'За овој вид работа е потребна дополнителна проверка.',
  TERMS_CHANGE: 'Одговорот ги менува условите. Усогласете го со објавата или прво изменете ја задачата.',
  TERMS_UNCLEAR: 'Не е јасно дали се менуваат условите. Одговорете според објавената задача.',
  CONTEXT: 'Наведете само детали поврзани со работата.',
  UNCONFIRMED: 'Проверката не заврши. Текстот не е објавен.',
}
const sq: Replies = {
  OK: 'Teksti e kaloi kontrollin.',
  INVALID_TEXT: 'Kontrolloni tekstin dhe hiqni shenjat e palejuara.',
  CONTACT: 'Hiqni të dhënat e kontaktit dhe lidhjet nga teksti publik.',
  PRIVATE_ADDRESS: 'Hiqni adresën e saktë dhe të dhënat për hyrjen. Mjafton qyteti ose lagjja.',
  PRIVATE_DATA: 'Hiqni të dhënat personale, numrat e dokumenteve dhe të dhënat e pagesës.',
  THREAT: 'Kërcënimet nuk lejohen. Përshkruani ngjarjen pa kërcënime.',
  ABUSE: 'Hiqni fyerjet dhe diskriminimin. Përshkruani përvojën konkrete.',
  UNSAFE: 'Përmbajtja që rrezikon të tjerët nuk mund të shfaqet publikisht.',
  REGULATED: 'Kjo lloj pune kërkon kontroll shtesë.',
  TERMS_CHANGE: 'Përgjigjja ndryshon kushtet. Përshtateni me njoftimin ose ndryshoni fillimisht detyrën.',
  TERMS_UNCLEAR: 'Nuk është e qartë nëse kushtet ndryshojnë. Përgjigjuni sipas detyrës së publikuar.',
  CONTEXT: 'Jepni vetëm hollësi që lidhen me punën.',
  UNCONFIRMED: 'Kontrolli nuk përfundoi. Teksti nuk është publikuar.',
}
const en: Replies = {
  OK: 'The text passed the check.',
  INVALID_TEXT: 'Please check the text and remove unsupported characters.',
  CONTACT: 'Please remove contact details and links from the public text.',
  PRIVATE_ADDRESS: 'Leave out the exact address and entry details. A town or neighborhood is enough.',
  PRIVATE_DATA: 'Remove personal data, document numbers and payment details.',
  THREAT: 'Threats are not allowed. Please describe what happened without threats.',
  ABUSE: 'Remove insults and discrimination. Please describe your experience.',
  UNSAFE: 'Content that may put others at risk cannot be posted publicly.',
  REGULATED: 'This type of work requires further checks.',
  TERMS_CHANGE: 'The answer changes the job terms. Please match the listing or update the job first.',
  TERMS_UNCLEAR: 'It is unclear whether the terms will change. Please answer according to the posted job.',
  CONTEXT: 'Please include only details about the work.',
  UNCONFIRMED: 'The check did not finish. Your text has not been posted.',
}

export function reasonText(language: Language, reason: PublicReason): string {
  if (language === 'sr-Cyrl') return cyrillic(sr[reason])
  return { 'sr-Latn': sr, bs, hr, sl, mk, sq, en }[language][reason]
}
