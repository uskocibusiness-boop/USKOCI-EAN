import { key } from './text.ts'

// A reviewed, whole-phrase glossary for objects with easily confused nearby
// services. Repair is not inspection, servicing, hire or work using the object.
// These are not new catalogue entries. They only provide a shared proposed
// name when two speakers describe the same work before either accepts it.
const groups = [
  ['Popravka dronova', 'Popravka drona', 'Popravak drona', 'Popravak dronova',
    'Popravilo drona', 'Popravilo dronov', 'Поправка на дрон', 'Поправка на дронови',
    'Riparim droni', 'Riparim i dronit', 'Riparim dronësh', 'Drone repair', 'Drone repairs'],
  ['Popravka mikroskopa', 'Popravak mikroskopa', 'Popravilo mikroskopa', 'Popravilo mikroskopov',
    'Поправка на микроскоп', 'Поправка на микроскопи', 'Riparim mikroskopi', 'Riparim i mikroskopit',
    'Microscope repair', 'Microscope repairs'],
  ['Popravka teleskopa', 'Popravak teleskopa', 'Popravilo teleskopa', 'Popravilo teleskopov',
    'Поправка на телескоп', 'Поправка на телескопи', 'Riparim teleskopi', 'Riparim i teleskopit',
    'Telescope repair', 'Telescope repairs'],
  ['Popravka projektora', 'Popravak projektora', 'Popravilo projektorja', 'Popravilo projektorjev',
    'Поправка на проектор', 'Поправка на проектори', 'Riparim projektori', 'Riparim i projektorit',
    'Projector repair', 'Projector repairs'],
  ['Popravka gramofona', 'Popravak gramofona', 'Popravilo gramofona', 'Popravilo gramofonov',
    'Поправка на грамофон', 'Поправка на грамофони', 'Riparim gramafoni', 'Riparim i gramafonit',
    'Record player repair', 'Record player repairs'],
] as const

const translations = new Map<string,string>()
for (const group of groups) {
  for (const form of group) {
    const exact = key(form)
    const previous = translations.get(exact)
    if (previous && previous !== group[0]) throw Error('AMBIGUOUS_SERVICE_TRANSLATION')
    translations.set(exact, group[0])
  }
}

export function equivalent(label: string): string | undefined {
  return translations.get(key(label))
}
