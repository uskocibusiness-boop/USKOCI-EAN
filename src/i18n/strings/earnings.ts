import type { FeatureStrings } from './types.ts'

export const earnings = {
  '{amount} po satu po osobi': {
    'sr-Cyrl': '{amount} по сату по особи', bs: '{amount} po satu po osobi', hr: '{amount} po satu po osobi',
    sl: '{amount} na uro na osebo', mk: '{amount} на час по лице', sq: '{amount} në orë për person',
    en: '{amount} per hour per person',
  },
  'Aktivni dogovori': {
    'sr-Cyrl': 'Активни договори', bs: 'Aktivni dogovori', hr: 'Aktivni dogovori', sl: 'Aktivni dogovori',
    mk: 'Активни договори', sq: 'Marrëveshjet aktive', en: 'Active agreements',
  },
  'Završeni dogovori': {
    'sr-Cyrl': 'Завршени договори', bs: 'Završeni dogovori', hr: 'Završeni dogovori', sl: 'Zaključeni dogovori',
    mk: 'Завршени договори', sq: 'Marrëveshjet e përfunduara', en: 'Completed agreements',
  },
  'Prethodna strana': {
    'sr-Cyrl': 'Претходна страна', bs: 'Prethodna stranica', hr: 'Prethodna stranica', sl: 'Prejšnja stran',
    mk: 'Претходна страница', sq: 'Faqja e mëparshme', en: 'Previous page',
  },
  'Nemate aktivnih dogovora.': {
    'sr-Cyrl': 'Немате активних договора.', bs: 'Nemate aktivnih dogovora.', hr: 'Nemate aktivnih dogovora.',
    sl: 'Nimate aktivnih dogovorov.', mk: 'Немате активни договори.', sq: 'Nuk keni marrëveshje aktive.',
    en: 'You have no active agreements.',
  },
  'Još nema završenih dogovora.': {
    'sr-Cyrl': 'Још нема завршених договора.', bs: 'Još nema završenih dogovora.',
    hr: 'Još nema završenih dogovora.', sl: 'Za zdaj ni zaključenih dogovorov.',
    mk: 'Сè уште нема завршени договори.', sq: 'Ende nuk ka marrëveshje të përfunduara.',
    en: 'No completed agreements yet.',
  },
  'Po satu': {
    'sr-Cyrl': 'По сату', bs: 'Po satu', hr: 'Po satu', sl: 'Na uro', mk: 'На час', sq: 'Në orë',
    en: 'Per hour',
  },
  'Sledeća strana': {
    'sr-Cyrl': 'Следећа страна', bs: 'Sljedeća stranica', hr: 'Sljedeća stranica', sl: 'Naslednja stran',
    mk: 'Следна страница', sq: 'Faqja tjetër', en: 'Next page',
  },
  'Moja zarada': {
    'sr-Cyrl': 'Моја зарада', bs: 'Moja zarada', hr: 'Moja zarada', sl: 'Moj zaslužek', mk: 'Моја заработка',
    sq: 'Fitimet e mia', en: 'My earnings',
  },
  'Predloženi iznosi': {
    'sr-Cyrl': 'Предложени износи',
    bs: 'Predloženi iznosi',
    hr: 'Predloženi iznosi',
    sl: 'Predlagani zneski',
    mk: 'Предложени износи',
    sq: 'Shumat e propozuara',
    en: 'Proposed amounts',
  },
  'Vidljivo samo vama': {
    'sr-Cyrl': 'Видљиво само вама', bs: 'Vidljivo samo vama', hr: 'Vidljivo samo vama', sl: 'Vidno samo vam',
    mk: 'Видливо само за вас', sq: 'E shihni vetëm ju', en: 'Only visible to you',
  },
  'Svaka valuta ima svoj zbir. Satnice su prikazane zasebno jer broj sati nije potvrđen.': {
    'sr-Cyrl': 'Свака валута има свој збир. Сатнице су приказане засебно јер број сати није потврђен.',
    bs: 'Svaka valuta ima svoj zbir. Satnice su prikazane zasebno jer broj sati nije potvrđen.',
    hr: 'Svaka valuta ima svoj zbroj. Satnice su prikazane zasebno jer broj sati nije potvrđen.',
    sl: 'Zneski so sešteti po valutah. Urne postavke so prikazane ločeno, ker število ur ni potrjeno.',
    mk: 'Износите се собираат за секоја валута посебно. Саатниците се прикажани одделно бидејќи бројот на часови не е потврден.',
    sq: 'Çdo monedhë ka totalin e vet. Pagesat për orë shfaqen veçmas sepse numri i orëve nuk është konfirmuar.',
    en: 'Each currency has its own total. Hourly rates are shown separately because the hours haven’t been confirmed.',
  },
  'Pregled dogovora ne potvrđuje uplatu.': {
    'sr-Cyrl': 'Преглед договора не потврђује уплату.', bs: 'Pregled dogovora ne potvrđuje uplatu.',
    hr: 'Pregled dogovora ne potvrđuje uplatu.', sl: 'Pregled dogovorov ne potrjuje plačila.',
    mk: 'Прегледот на договори не е потврда за уплата.',
    sq: 'Përmbledhja e marrëveshjeve nuk konfirmon pagesën.', en: 'This summary doesn’t confirm payment.',
  },
} satisfies FeatureStrings
