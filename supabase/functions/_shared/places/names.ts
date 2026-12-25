import type { Language } from '../region/index.ts'

type Names = {
  labels?: Partial<Record<Language, string>>
  aliases?: readonly string[]
}

/** Curated variants only. An alias is a lookup hint, never a submitted address. */
export const names: Readonly<Partial<Record<number, Names>>> = {
  792680: {
    labels: { en: 'Belgrade', mk: 'Белград' },
    aliases: ['Beogradu', 'Beograda', 'BG', 'BGD', 'Beogradom'],
  },
  3194360: { aliases: ['Novom Sadu', 'Novog Sada', 'NS', 'NoviSad'] },
  787657: { aliases: ['Nišu', 'Niša'] },
  789128: { aliases: ['Kragujevcu', 'Kragujevca', 'KG'] },
  3189595: { aliases: ['Subotici', 'Subotice', 'Suboticu', 'Szabadka'] },
  792078: { aliases: ['Čačku', 'Čačka'] },
  788709: { aliases: ['Leskovcu', 'Leskovca'] },
  787595: { aliases: ['Novom Pazaru', 'Novog Pazara'] },
  789107: { aliases: ['Kraljevu', 'Kraljeva'] },
  783814: { aliases: ['Zrenjaninu', 'Zrenjanina'] },
  787237: { aliases: ['Pančevu', 'Pančeva'] },
  788975: { aliases: ['Kruševcu', 'Kruševca'] },
  3188434: { aliases: ['Užicu', 'Užica'] },
  785756: { aliases: ['Smederevu', 'Smedereva'] },
  3188402: { aliases: ['Valjevu', 'Valjeva'] },
  784227: { aliases: ['Vranju', 'Vranja'] },
  3191376: { aliases: ['Šapcu', 'Šapca'] },
  784024: { aliases: ['Zaječaru', 'Zaječara'] },
  3190342: { aliases: ['Somboru', 'Sombora'] },
  789518: { aliases: ['Kikindi', 'Kikinde'] },
  786827: { aliases: ['Požarevcu', 'Požarevca'] },
  787050: { aliases: ['Pirotu', 'Pirota'] },
  792456: { aliases: ['Boru', 'Bora'] },
  3190103: { aliases: ['Sremskoj Mitrovici', 'Sremske Mitrovice'] },
  784136: { aliases: ['Vršcu', 'Vršca'] },
  789923: { aliases: ['Jagodini', 'Jagodine'] },
  3196153: { aliases: ['Loznici', 'Loznice'] },
  3191429: { aliases: ['Rumi', 'Rume'] },
  3204674: { aliases: ['Bačkoj Palanci', 'Bačke Palanke'] },
  786690: { aliases: ['Prokuplju', 'Prokuplja'] },
  785753: { aliases: ['Smederevskoj Palanci', 'Smederevske Palanke'] },
  3187297: { aliases: ['Vrbasu', 'Vrbasa'] },
  792814: { aliases: ['Bečeju', 'Bečeja'] },
  6619277: { aliases: ['Knjaževcu', 'Knjaževca'] },
  790015: { aliases: ['Inđiji', 'Inđije', 'Indija', 'Indiji', 'Indije'] },
  793111: { aliases: ['Aranđelovcu', 'Aranđelovca', 'Arandelovac', 'Arandelovcu', 'Arandelovca'] },
  790367: { aliases: ['Gornjem Milanovcu', 'Gornjeg Milanovca'] },
  784873: { aliases: ['Trsteniku', 'Trstenika'] },
  791678: { aliases: ['Ćupriji', 'Ćuprije'] },
  785965: { aliases: ['Senti', 'Sente'] },
  3204793: { aliases: ['Apatinu', 'Apatina'] },
  787718: { aliases: ['Negotinu', 'Negotina'] },
  785559: { aliases: ['Staroj Pazovi', 'Stare Pazove'] },
  3204672: { aliases: ['Bačkoj Topoli', 'Bačke Topole'] },
  793138: { aliases: ['Aleksincu', 'Aleksinca'] },
  784141: { aliases: ['Vrnjačkoj Banji', 'Vrnjačke Banje'] },
  789600: { aliases: ['Kanjiži', 'Kanjiže'] },
  3190101: { aliases: ['Sremskim Karlovcima', 'Sremskih Karlovaca'] },
  3204623: { aliases: ['Bajinoj Bašti', 'Bajine Bašte'] },
  787215: { aliases: ['Paraćinu', 'Paraćina'] },
  3202900: { aliases: ['Čajetini', 'Čajetine'] },
  784800: { aliases: ['Tutinu', 'Tutina'] },
  3192404: { aliases: ['Prijepolju', 'Prijepolja'] },
  3192450: { aliases: ['Priboju', 'Priboja'] },
  784630: { aliases: ['Velikoj Plani', 'Velike Plane'] },
  786824: { aliases: ['Požegi', 'Požege', 'Požezi'] },
  787610: { aliases: ['Novom Bečeju', 'Novog Bečeja'] },
  789988: { aliases: ['Ivanjici', 'Ivanjice'] },
  791487: { aliases: ['Dimitrovgradu', 'Dimitrovgrada'] },
  3190776: { aliases: ['Sjenici', 'Sjenice'] },
  3194407: { aliases: ['Novoj Varoši', 'Nove Varoši'] },
  792892: { aliases: ['Barajevu', 'Barajeva'] },
  791704: { aliases: ['Čukarici', 'Čukarice'] },
  790132: { aliases: ['Grockoj', 'Grocke', 'Grocki'] },
  788771: { aliases: ['Lazarevcu', 'Lazarevca'] },
  787893: { aliases: ['Mladenovcu', 'Mladenovca'] },
  787607: { aliases: ['Novom Beogradu', 'Novog Beograda', 'NBG', 'NBGD', 'New Belgrade'] },
  787516: { aliases: ['Obrenovcu', 'Obrenovca'] },
  865964: { aliases: ['Paliluli', 'Palilule'] },
  786500: { aliases: ['Rakovici', 'Rakovice'] },
  865958: { aliases: ['Savskom vencu', 'Savskog venca'] },
  785671: { aliases: ['Sopotu', 'Sopota'] },
  865971: { aliases: ['Starom gradu', 'Starog grada'] },
  785288: { aliases: ['Surčinu', 'Surčina'] },
  845271: { aliases: ['Voždovcu', 'Voždovca'] },
  784252: { aliases: ['Vračaru', 'Vračara'] },
  783920: { aliases: ['Zemunu', 'Zemuna'] },
  845667: { aliases: ['Zvezdari', 'Zvezdare'] },
  3191281: { aliases: ['Sarajevu', 'Sarajeva'] },
  3204541: { aliases: ['Banjaluka', 'Banjoj Luci', 'Banjaluci', 'Banja Luci', 'Banje Luke', 'Banju Luku'] },
  3188582: { aliases: ['Tuzli', 'Tuzle', 'Tuzlu'] },
  3194828: { aliases: ['Mostaru', 'Mostara'] },
  3186573: { aliases: ['Zenici', 'Zenice', 'Zenicu'] },
  3186886: { aliases: ['ZG', 'Zagrebu', 'Zagreba'] },
  3190261: { aliases: ['Splitu', 'Splita'] },
  3191648: { aliases: ['Rijeci', 'Rijeke', 'Rijeku'] },
  3193935: { aliases: ['Osijeku', 'Osijeka'] },
  3201047: { aliases: ['Dubrovniku', 'Dubrovnika'] },
  3186952: { aliases: ['Zadru', 'Zadra'] },
  3192224: { aliases: ['Puli', 'Pule', 'Pulu'] },
  3202220: { aliases: ['Dakovo'] },
  3196359: { aliases: ['LJ', 'Ljubljani', 'Ljubljano', 'Ljubljane'] },
  3195506: { aliases: ['Mariboru', 'Maribora'] },
  3197753: { aliases: ['Kopru', 'Kopra'] },
  3202781: { aliases: ['Celju', 'Celja'] },
  3193044: { aliases: ['PG', 'Podgorici', 'Podgoricu', 'Podgorice'] },
  3204509: { aliases: ['Baru', 'Bara'] },
  3203106: { aliases: ['Budvi', 'Budvu', 'Budve'] },
  3194494: { aliases: ['Nikšiću', 'Nikšića'] },
  3193413: { aliases: ['Petrovcu na Moru', 'Petrovca na Moru'] },
  3197538: { aliases: ['Kotoru', 'Kotora'] },
  3188516: { labels: { sq: 'Ulqin' } },
  785842: {
    labels: { 'sr-Latn': 'Skoplje', 'sr-Cyrl': 'Скопље', sq: 'Shkup' },
    aliases: ['Shkupi', 'Skoplju', 'Skopju'],
  },
  863850: { aliases: ['Gjorche Petrov', 'Djorče Petrov', 'Gorče Petrov'] },
  788886: { labels: { sq: 'Kumanovë' } },
  792578: { labels: { sq: 'Manastir' }, aliases: ['Bitoli', 'Bitole'] },
  785082: { labels: { sq: 'Tetovë' }, aliases: ['Tetovu', 'Tetova'] },
  785482: { aliases: ['Shtip'] },
  789403: { aliases: ['Kochani'] },
  789527: { labels: { sq: 'Kërçovë' }, aliases: ['Kërçova', 'Kichevo'] },
  785387: { labels: { sq: 'Strugë' } },
  787487: { labels: { sq: 'Ohër' }, aliases: ['Ohridu', 'Ohrida'] },
  791606: { labels: { sq: 'Dibër' } },
  3183875: {
    labels: { 'sr-Latn': 'Tirana', 'sr-Cyrl': 'Тирана', bs: 'Tirana', hr: 'Tirana', sl: 'Tirana', mk: 'Тирана', en: 'Tirana' },
    aliases: ['Tiranu', 'Tirani'],
  },
  3185728: { labels: { 'sr-Latn': 'Drač', 'sr-Cyrl': 'Драч' }, aliases: ['Durrësi'] },
  3184081: { labels: { 'sr-Latn': 'Skadar', 'sr-Cyrl': 'Скадар' }, aliases: ['Shkodra'] },
  3183719: { aliases: ['Vlora', 'Valona'] },
  782756: { aliases: ['Korça'] },
  783148: { aliases: ['Gjirokastra'] },
  363243: { aliases: ['Saranda'] },
}

/** Keep the distinction between Macedonian Ѓ/Ќ and Г/К before decomposing Latin accents. */
const cyrillic: Readonly<Record<string, string>> = {
  а: 'a', б: 'b', в: 'v', г: 'g', д: 'd', ђ: 'dj', е: 'e', ж: 'z', з: 'z', и: 'i',
  ј: 'j', к: 'k', л: 'l', љ: 'lj', м: 'm', н: 'n', њ: 'nj', о: 'o', п: 'p', р: 'r',
  с: 's', т: 't', ћ: 'c', у: 'u', ф: 'f', х: 'h', ц: 'c', ч: 'c', џ: 'dz', ш: 's',
  ѓ: 'gj', ѕ: 'dz', ќ: 'kj',
}

export function searchKey(text: string): string {
  return text.toLowerCase().normalize('NFC')
    .replace(/[\u0400-\u04ff]/g, letter => cyrillic[letter] ?? ' ')
    .replace(/đ/g, 'dj').normalize('NFKD').replace(/[\u0300-\u036f]/g, '')
    .replace(/[^a-z0-9]+/g, ' ').trim()
}


/** A preview is a view, never proof of a pin. Match the whole subject and
 * each stated locality both in the conversation and in the enlarged map. */
export function matchesMapLabel(query:string,label:string,areaOnly=false) {
  const [subject,city,...parents]=query.split(',').map(searchKey)
  const parts=label.split(',').map(searchKey)
  if (!city || !subject || city===subject || !parts[0] || parts[0]===city ||
      ![city,...parents].every(parent=>parent && parts.slice(1).includes(parent))) return false
  if (areaOnly) return parts[0]===subject
  const local=parts.slice(0,parts.indexOf(city))
  // A house number can be a separate field before the road in the label.
  const number=subject.match(/^(.+) (\d+[a-z]?)$/)
  return local.some(name=>(' '+name+' ').includes(' '+subject+' ')) ||
    !!(number && local.includes(number[1]!) && local.includes(number[2]!))
}