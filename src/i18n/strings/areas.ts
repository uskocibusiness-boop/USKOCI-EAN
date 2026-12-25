import type { FeatureStrings } from './types.ts'

export const areas = {
  'Mapa': {
    'sr-Cyrl': 'Мапа', bs: 'Mapa', hr: 'Karta', sl: 'Zemljevid', mk: 'Карта', sq: 'Harta', en: 'Map',
  },
  'Sva mesta': {
    'sr-Cyrl': 'Сва места', bs: 'Sva mjesta', hr: 'Sva mjesta', sl: 'Vsi kraji', mk: 'Сите места',
    sq: 'Të gjitha vendet', en: 'All places',
  },
  'Deo mape': {
    'sr-Cyrl': 'Део мапе', bs: 'Dio karte', hr: 'Dio karte', sl: 'Del zemljevida', mk: 'Дел од картата',
    sq: 'Pjesë e hartës', en: 'Map area',
  },
  'U blizini': {
    'sr-Cyrl': 'У близини', bs: 'U blizini', hr: 'U blizini', sl: 'V bližini', mk: 'Во близина',
    sq: 'Në afërsi', en: 'Nearby',
  },
  'Sve zemlje': {
    'sr-Cyrl': 'Све земље', bs: 'Sve zemlje', hr: 'Sve države', sl: 'Vse države', mk: 'Сите држави',
    sq: 'Të gjitha shtetet', en: 'All countries',
  },
  'Rad ili polazak u krugu': {
    'sr-Cyrl': 'Рад или полазак у кругу', bs: 'Rad ili polazak u krugu', hr: 'Rad ili polazak u krugu',
    sl: 'Delo ali odhod v krogu', mk: 'Работа или поаѓање во кругот',
    sq: 'Punë ose nisje brenda rrezes', en: 'Work or pickup within a radius',
  },
  'Za prevoz se računaju sva mesta na ruti.': {
    'sr-Cyrl': 'За превоз се рачунају сва места на рути.', bs: 'Za prijevoz se računaju sva mjesta na ruti.',
    hr: 'Za prijevoz se računaju sva mjesta na ruti.', sl: 'Pri prevozu se upoštevajo vsi kraji na poti.',
    mk: 'За превоз се земаат предвид сите места на рутата.',
    sq: 'Për transportin merren parasysh të gjitha vendet në itinerar.',
    en: 'For transport, any stop on the route can match.',
  },
  'Za prevoz se računa samo mesto polaska.': {
    'sr-Cyrl': 'За превоз се рачуна само место поласка.', bs: 'Za prijevoz se računa samo mjesto polaska.',
    hr: 'Za prijevoz se računa samo mjesto polaska.', sl: 'Pri prevozu se upošteva samo kraj odhoda.',
    mk: 'За превоз се зема предвид само местото на поаѓање.',
    sq: 'Për transportin merret parasysh vetëm vendi i nisjes.',
    en: 'For transport, only the starting point counts.',
  },
  'Radijus u kilometrima': {
    'sr-Cyrl': 'Радијус у километрима', bs: 'Radijus u kilometrima', hr: 'Polumjer u kilometrima',
    sl: 'Polmer v kilometrih', mk: 'Радиус во километри', sq: 'Rrezja në kilometra', en: 'Radius in kilometres',
  },
  'Unesite broj od 1 do 500.': {
    'sr-Cyrl': 'Унесите број од 1 до 500.', bs: 'Unesite broj od 1 do 500.', hr: 'Unesite broj od 1 do 500.',
    sl: 'Vnesite število od 1 do 500.', mk: 'Внесете број од 1 до 500.',
    sq: 'Vendosni një numër nga 1 deri në 500.', en: 'Enter a number from 1 to 500.',
  },
  'Grad ili opština': {
    'sr-Cyrl': 'Град или општина', bs: 'Grad ili općina', hr: 'Grad ili općina', sl: 'Mesto ali občina',
    mk: 'Град или општина', sq: 'Qyteti ose bashkia', en: 'City or municipality',
  },
  'Promenite mesto': {
    'sr-Cyrl': 'Промените место', bs: 'Promijenite mjesto', hr: 'Promijenite mjesto', sl: 'Spremenite kraj',
    mk: 'Променете го местото', sq: 'Ndryshoni vendin', en: 'Change location',
  },
  'Uklonite mesto': {
    'sr-Cyrl': 'Уклоните место', bs: 'Uklonite mjesto', hr: 'Uklonite mjesto', sl: 'Odstranite kraj',
    mk: 'Отстранете го местото', sq: 'Hiqni vendin', en: 'Clear location',
  },
  'Uklonite ograničenje sa mape': {
    'sr-Cyrl': 'Уклоните ограничење са мапе', bs: 'Uklonite ograničenje s karte', hr: 'Uklonite ograničenje s karte',
    sl: 'Odstranite omejitev območja na zemljevidu', mk: 'Отстранете го ограничувањето од картата',
    sq: 'Hiqni kufizimin e zonës në hartë', en: 'Clear map area filter',
  },
  'Udaljenost od centra mesta': {
    'sr-Cyrl': 'Удаљеност од центра места', bs: 'Udaljenost od centra mjesta', hr: 'Udaljenost od središta mjesta',
    sl: 'Oddaljenost od središča kraja', mk: 'Оддалеченост од центарот на местото',
    sq: 'Largësia nga qendra e vendit', en: 'Distance from the town centre',
  },
  'Udaljenost od moje lokacije': {
    'sr-Cyrl': 'Удаљеност од моје локације', bs: 'Udaljenost od moje lokacije', hr: 'Udaljenost od moje lokacije',
    sl: 'Oddaljenost od moje lokacije', mk: 'Оддалеченост од мојата локација',
    sq: 'Largësia nga vendndodhja ime', en: 'Distance from my location',
  },
  'Ručni unos': {
    'sr-Cyrl': 'Ручни унос', bs: 'Ručni unos', hr: 'Ručni unos', sl: 'Ročni vnos', mk: 'Рачен внес',
    sq: 'Vendoseni vetë', en: 'Enter distance',
  },
  'Za pretragu se koristi približan položaj. Ne čuvamo ga u sačuvanim pretragama.': {
    'sr-Cyrl': 'За претрагу се користи приближан положај. Не чувамо га у сачуваним претрагама.',
    bs: 'Za pretragu koristimo približnu lokaciju. Ne pohranjujemo je u sačuvanim pretragama.',
    hr: 'Za pretraživanje koristimo približnu lokaciju. Ne spremamo je u spremljene pretrage.',
    sl: 'Za iskanje uporabimo približno lokacijo. V shranjenih iskanjih je ne hranimo.',
    mk: 'За пребарувањето се користи приближната локација. Не ја зачувуваме во зачуваните пребарувања.',
    sq: 'Për kërkimin përdorim vendndodhjen e përafërt. Ajo nuk përfshihet në kërkimet e ruajtura.',
    en: 'We use your approximate location for this search. It isn’t stored in saved searches.',
  },
  'Nema tog mesta na spisku. Možete izabrati područje na mapi.': {
    'sr-Cyrl': 'Нема тог места на списку. Можете изабрати подручје на мапи.',
    bs: 'Tog mjesta nema na listi. Možete odabrati područje na karti.',
    hr: 'Tog mjesta nema na popisu. Možete odabrati područje na karti.',
    sl: 'Tega kraja ni na seznamu. Območje lahko izberete na zemljevidu.',
    mk: 'Местото го нема на списокот. Може да изберете област на картата.',
    sq: 'Ky vend nuk është në listë. Mund të zgjidhni një zonë në hartë.',
    en: 'This place isn’t listed. You can choose an area on the map.',
  },
  'Dozvola za lokaciju nije data. Možete ručno izabrati mesto.': {
    'sr-Cyrl': 'Дозвола за локацију није дата. Можете ручно изабрати место.',
    bs: 'Pristup lokaciji nije odobren. Možete ručno odabrati mjesto.',
    hr: 'Pristup lokaciji nije dopušten. Možete ručno odabrati mjesto.',
    sl: 'Dostop do lokacije ni dovoljen. Kraj lahko izberete ročno.',
    mk: 'Пристапот до локацијата не е дозволен. Може рачно да изберете место.',
    sq: 'Nuk është dhënë leje për vendndodhjen. Mund ta zgjidhni vendin vetë.',
    en: 'Location access wasn’t granted. You can choose a place manually.',
  },
  'Lokacija je isključena na telefonu.': {
    'sr-Cyrl': 'Локација је искључена на телефону.', bs: 'Lokacija je isključena na telefonu.',
    hr: 'Lokacija je isključena na telefonu.', sl: 'Lokacija je v telefonu izklopljena.',
    mk: 'Локацијата е исклучена на телефонот.', sq: 'Vendndodhja është çaktivizuar në telefon.',
    en: 'Location is turned off on your phone.',
  },
  'Moja lokacija': {
    'sr-Cyrl': 'Моја локација', bs: 'Moja lokacija', hr: 'Moja lokacija', sl: 'Moja lokacija',
    mk: 'Моја локација', sq: 'Vendndodhja ime', en: 'My location',
  },
} satisfies FeatureStrings
