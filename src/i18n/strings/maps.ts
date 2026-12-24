import type { FeatureStrings } from './types.ts'

export const maps = {
  'Izvori mape': {
    'sr-Cyrl': 'Извори мапе', bs: 'Izvori karte', hr: 'Izvori karte', sl: 'Viri zemljevida',
    mk: 'Извори на картата', sq: 'Burimet e hartës', en: 'Map sources',
  },
  'Lokacija nije dostupna.': {
    'sr-Cyrl': 'Локација није доступна.', bs: 'Lokacija nije dostupna.', hr: 'Lokacija nije dostupna.',
    sl: 'Lokacija ni na voljo.', mk: 'Локацијата не е достапна.', sq: 'Vendndodhja nuk është e disponueshme.',
    en: 'Location unavailable.',
  },
  'Mapa za izbor mesta': {
    'sr-Cyrl': 'Мапа за избор места', bs: 'Karta za izbor mjesta', hr: 'Karta za odabir mjesta',
    sl: 'Zemljevid za izbiro lokacije', mk: 'Карта за избор на место', sq: 'Harta për zgjedhjen e vendit',
    en: 'Location picker map',
  },
  'Mapa zadataka': {
    'sr-Cyrl': 'Мапа задатака', bs: 'Karta zadataka', hr: 'Karta zadataka', sl: 'Zemljevid nalog',
    mk: 'Карта на задачи', sq: 'Harta e detyrave', en: 'Task map',
  },
  'Za nove delove mape potrebna je internet veza.': {
    'sr-Cyrl': 'За нове делове мапе потребна је интернет веза.',
    bs: 'Za nove dijelove karte potrebna je internetska veza.',
    hr: 'Za nove dijelove karte potrebna je internetska veza.',
    sl: 'Za nove dele zemljevida potrebujete internetno povezavo.',
    mk: 'За нови делови од картата е потребна интернет-врска.',
    sq: 'Për të parë pjesë të reja të hartës ju duhet lidhje interneti.',
    en: 'Connect to the internet to load new areas of the map.',
  },
  'Mapa se još učitava.': {
    'sr-Cyrl': 'Мапа се још учитава.', bs: 'Karta se još učitava.', hr: 'Karta se još učitava.',
    sl: 'Zemljevid se še nalaga.', mk: 'Картата сè уште се вчитува.',
    sq: 'Harta po ngarkohet ende.', en: 'The map is still loading.',
  },
  'Mapa trenutno nije dostupna.': {
    'sr-Cyrl': 'Мапа тренутно није доступна.', bs: 'Karta trenutno nije dostupna.',
    hr: 'Karta trenutačno nije dostupna.', sl: 'Zemljevid trenutno ni na voljo.',
    mk: 'Картата во моментов не е достапна.', sq: 'Harta nuk është e disponueshme për momentin.',
    en: 'The map is currently unavailable.',
  },
} satisfies FeatureStrings
