import { WORKER_AREA_LIMIT } from './workerRegions.mjs';
import { clarificationQuestion } from './conversationIntent.mjs';
import { workerAreaCityKey } from './workerAreaResolver.mjs';
/**
 * Post-provider admission for the current Worker area list. Gemini proposes
 * the list; the resolver and DB validate it. This guard checks bounds and
 * radius provenance, and prevents new unvalidated territory claims in a bio.
 * Its bounded recognizer is not a gazetteer or geocoder and never grants
 * work territory, including when areaRequests is omitted.
 */
const letters = '[\\p{L}]';
const capitals = '[\\p{Lu}]';
const namedPlace = `${capitals}${letters}+(?:\\s+${capitals}${letters}+){0,2}`;
const areaCommandWords = new Set(['dodaj', 'dodajte', 'dodam', 'ubaci', 'ubacite', 'ubacim', 'proširi', 'proširite', 'zameni', 'zamenite', 'promeni', 'promenite']);
const pair = new RegExp(`(?:^|[\\s,;])(?:u\\s+)?(${namedPlace})\\s+(?:i|ili|a)\\s+(?:u\\s+)?(${namedPlace})(?=$|[\\s,.;!?])`, 'u');
const commaPair = new RegExp(`(?:^|[\\s,;])(${namedPlace})\\s*,\\s*(${namedPlace})(?=$|[\\s,.;!?])`, 'u');
const broadScope = /(?:^|[^\p{L}])(?:(?:širom\s+)?(?:cela|cele|celoj|celu|ceo|celom|čitava|čitave|čitavoj|čitavu|čitav)|širom|svuda(?:\s+po)?|po\s+(?:celoj|celom)|u\s+(?:celoj|celom)|na\s+(?:području|teritoriji)\s+(?:cele|čitave))?\s*(?:republike?\s+)?(srbija|srbije|srbiji|srbiju|vojvodina|vojvodine|vojvodini|vojvodinu|šumadija|šumadije|šumadiji|balkan|balkana|balkanu|svet|svetu|sveta|država|države|državi|zemlja|zemlje|zemlji|region|regiona|regija|regije|regiji|pokrajina|pokrajine|pokrajini|svuda|bilo gde|gde god)(?=$|[^\p{L}])/iu;
const country = /(?:^|[^\p{L}])(?:srbija|srbije|srbiji|srbiju)(?=$|[^\p{L}])/iu;
const countryWork = /(?:^|[^\p{L}])(?:radim|radimo|dolazim|idem|prihvatam|pokrivam|poslovi|rad)\s+(?:po|u|na)\s+(?:srbija|srbije|srbiji|srbiju)(?=$|[^\p{L}])/iu;
const namedRegion = /(?:^|[^\p{L}])(?:vojvodina|vojvodine|vojvodini|vojvodinu|šumadija|šumadije|šumadiji|balkan|balkana|balkanu)(?=$|[^\p{L}])/iu;
const surroundings = /(?:^|[^\p{L}])(?:okolina|okolini|okolinu|okolna|okolnim|okolo)(?=$|[^\p{L}])/iu;
const distance = /(?:^|[^\p{L}])\d{1,3}\s*(?:km|kilomet(?:ar|ra|ara|ri))(?=$|[^\p{L}])/iu;
const cityDistancePair = new RegExp(`(?:^|[^\\p{L}])(?:u\\s+)?(${namedPlace})\\s+(?:do\\s+)?\\d{1,3}\\s*(?:km|kilomet(?:ar|ra|ara|ri))\\s+(?:i|ili|a)\\s+(?:u\\s+)?(${namedPlace})\\s+(?:do\\s+)?\\d{1,3}\\s*(?:km|kilomet(?:ar|ra|ara|ri))(?=$|[^\\p{L}])`, 'iu');
const workCorridor = new RegExp(`(?:^|[^\\p{L}])(?:radim|prihvatam|dolazim|idem|poslovi|područje)\\s+(?:od\\s+)?${namedPlace}\\s+do\\s+${namedPlace}(?=$|[^\\p{L}])`, 'iu');
const routeCorridor = new RegExp(`(?:^|[^\\p{L}])(?:na\\s+relaciji|između)\\s+${namedPlace}\\s*[-–—]\\s*${namedPlace}(?=$|[^\\p{L}])`, 'iu');
// Proper-name casing is not reliable in chat. These are deliberately bounded
// city aliases, not a claim that we can resolve arbitrary locality names. A
// joined pair is rejected only when both aliases identify different cities.
const knownCity = '(?:novi\\s+sad|novom\\s+sadu|novog\\s+sada|beograd(?:u|a)?|niš(?:u|a)?|kragujev(?:ac|cu|ca))';
const knownCityPair = new RegExp(`(?:^|[^\\p{L}])(${knownCity})(?:\\s*,\\s*|\\s+(?:i|ili|a)\\s+)(?:u\\s+)?(${knownCity})(?=$|[^\\p{L}])`, 'iu');
const knownCityId = value => {
  const city = normalize(value).toLocaleLowerCase('sr');
  if (/^nov(?:i sad|om sadu|og sada)$/u.test(city)) return 'NOVI_SAD';
  if (/^beograd(?:u|a)?$/u.test(city)) return 'BEOGRAD';
  if (/^niš(?:u|a)?$/u.test(city)) return 'NIS';
  if (/^kragujev(?:ac|cu|ca)$/u.test(city)) return 'KRAGUJEVAC';
  return null;
};
const remoteOnly = /(?:^|[^\p{L}])(?:samo|isključivo)\s+(?:za\s+)?(?:onlajn|online|na\s+daljinu|remote)(?:\s+rad)?(?=$|[^\p{L}])/iu;
const onSiteWork = /(?:^|[^\p{L}])(?:terenski\s+rad|na\s+terenu|na\s+lokaciji|uživo|na\s+licu\s+mesta|dolazim)(?=$|[^\p{L}])/iu;
const remoteAreaOnly = text => {
  const remote = remoteOnly.exec(text);
  if (!remote || onSiteWork.test(text)) return false;
  // "samo online prevod" qualifies a separate service, not the preceding
  // on-site area. A remote-only area clause ends at "online" or "online rad".
  const tail = text.slice(remote.index + remote[0].length).trim();
  const administrativeTail = new RegExp(`^[Uu]\\s+${namedPlace}(?:\\s+i\\s+(?:okolin[\\p{L}]*|${namedPlace}))?[.!?]*$`, 'u');
  if (tail && !administrativeTail.test(tail) && !/^[.!?]+$/u.test(tail)) return false;
  return remoteOnly.test(text.slice(0, 25)) ||
    /(?:ali|nego|[,;])\s*(?:samo|isključivo)\s+(?:za\s+)?(?:onlajn|online|na\s+daljinu|remote)/iu.test(text) ||
    /(?:živim|adres|prebivališt)/iu.test(text.slice(0, remote.index));
};
const cyrillic = Object.fromEntries([
  ['А','A'],['Б','B'],['В','V'],['Г','G'],['Д','D'],['Ђ','Đ'],['Е','E'],['Ж','Ž'],['З','Z'],['И','I'],['Ј','J'],
  ['К','K'],['Л','L'],['Љ','Lj'],['М','M'],['Н','N'],['Њ','Nj'],['О','O'],['П','P'],['Р','R'],['С','S'],['Т','T'],
  ['Ћ','Ć'],['У','U'],['Ф','F'],['Х','H'],['Ц','C'],['Ч','Č'],['Џ','Dž'],['Ш','Š'],
  ['а','a'],['б','b'],['в','v'],['г','g'],['д','d'],['ђ','đ'],['е','e'],['ж','ž'],['з','z'],['и','i'],['ј','j'],
  ['к','k'],['л','l'],['љ','lj'],['м','m'],['н','n'],['њ','nj'],['о','o'],['п','p'],['р','r'],['с','s'],['т','t'],
  ['ћ','ć'],['у','u'],['ф','f'],['х','h'],['ц','c'],['ч','č'],['џ','dž'],['ш','š'],
]);
const normalize = value => String(value ?? '').normalize('NFKC').replace(/[\u0400-\u04ff]/gu, letter => cyrillic[letter] ?? letter)
  .replace(/\s+/gu, ' ').trim();
const clauses = text => text.split(/\s*(?:[;.!?]+|,\s*(?:a|ali)\s+)\s*/iu)
  .flatMap(clause => {
    // A comma after a remote-only service can introduce an independent on-site
    // service. Keep ordinary comma-separated place lists intact.
    const comma = clause.indexOf(',');
    return comma >= 0 && remoteOnly.test(clause.slice(0, comma))
      ? [clause.slice(0, comma), clause.slice(comma + 1)] : [clause];
  }).map(clause => clause.trim()).filter(Boolean);
const withoutIdentityIntroduction = text => {
  if (!/^(?:zovem se|moje ime je|ime mi je|ja sam)\b/iu.test(text) &&
    !new RegExp(`^${namedPlace}\\s+i\\s+${namedPlace}\\s+rade\\s+sa\\s+mnom(?:,|$)`, 'u').test(text)) return text;
  const comma = text.indexOf(',');
  return comma < 0 ? '' : text.slice(comma + 1).trim();
};
const onSiteClauses = text => clauses(text).map(withoutIdentityIntroduction)
  .filter(clause => clause && !/^(?:živim|stanujem|prebivalište|adresa\s+(?:mi\s+)?je)\b/iu.test(clause)
    && !(remoteOnly.test(clause) && !onSiteWork.test(clause)));
const onSiteText = text => onSiteClauses(text).join('. ');
const remoteWithoutOnSiteArea = text => remoteOnly.test(text) && (remoteAreaOnly(text) || !onSiteText(text));
const bioAreaClaim = text => broadScope.test(normalize(text)) || classifyWorkerAreaRequest(text) !== 'NONE';
const scrubAreaBio = text => text.split(/(?<=[.!?])\s+|[,;]\s*/u).map(part => part.trim())
  .filter(part => part && !bioAreaClaim(part) && !country.test(part) && !namedRegion.test(part))
  .map(part => `${part.replace(/[.!?]+$/u, '')}.`).join(' ');

/** A failed geocoder cannot confirm the area, but it need not erase Gemini's
 * useful question. Strip any preceding save claim and keep only an area
 * clarification; a provider outage remains a technical status. */
export function workerAreaFailureReply(message, code) {
  if (code === 'WORKER_AREA_INVALID' || code === 'WORKER_AREA_UNRESOLVED') {
    const question = clarificationQuestion(message);
    if (question && /(?:^|[^\p{L}])(?:gde|grad\p{L}*|mest\p{L}*|područ\p{L}*|okolin\p{L}*|udaljen\p{L}*|radijus|kilomet\p{L}*|km)(?=$|[^\p{L}])/iu.test(normalize(question)))
      return question;
    // WI-30 (DEV probe 06.12.2026): "Vračar i Stari grad" or "Surčin i Zemun" got a technical paragraph. Work areas are kept
    // per city today, so ask that, once, in plain words; nothing already in the draft is lost.
    return 'Koji grad ili područje rada želite da navedete? Na primer: „Beograd“, „cela Vojvodina“ ili „cela Srbija“.';
  }
  return 'Provera područja rada trenutno nije dostupna. Vaša poruka ostaje u razgovoru; prethodno područje i opis ostaju u nacrtu, uz ostale jasne izmene.';
}
export function classifyWorkerAreaRequest(input) {
  const normalized = normalize(input);
  if (!normalized) return 'NONE';
  // A stated exclusion or a remote-only correction is not a request to add
  // on-site coverage. Let the ordinary service-mode conversation handle it.
  if (remoteWithoutOnSiteArea(normalized)) return 'NONE';
  const text = onSiteText(normalized);
  if (!text) return 'NONE';
  // A current single-city correction supersedes cities mentioned as history
  // or family context; those mentions are not a request for two work areas.
  const currentSingleCity = new RegExp(`(?:^|[^\\p{L}])(?:(?:sad|sada|trenutno)\\s+)?radim\\s+samo\\s+u\\s+${namedPlace}(?=$|[^\\p{L}])`, 'iu').exec(text);
  if (currentSingleCity && (/(?:^|[^\p{L}])(?:sad|sada|trenutno)(?=$|[^\p{L}])/iu.test(currentSingleCity[0]) ||
    /(?:ranije|nekad|porodic)/iu.test(text.slice(0, currentSingleCity.index)))) return 'NONE';
  // Whole-country/region language takes precedence over a place-like pair.
  const broad = broadScope.exec(text);
  if (broad) {
    const before = text.slice(Math.max(0, broad.index - 40), broad.index);
    const after = text.slice(broad.index + broad[0].length);
    const localityCorrection = new RegExp(`(?:^|[^\\p{L}])(?:[Aa]li|[Nn]ego)\\s+(?:[Ss]ada\\s+)?[Ss]amo\\s+(?:[Uu]\\s+)?${namedPlace}(?=$|[,.;!?])`, 'u');
    if (/(?:^|[^\p{L}])(?:ne\s+(?:želim|radim|idem|prihvatam|nudim)|neću|nemoj|bez)\s*$/iu.test(before)
      || localityCorrection.test(after)) return 'NONE';
    if (country.test(broad[1])) return 'COUNTRY';
    return 'REGION';
  }
  if (countryWork.test(text) || /^(?:srbija|srbije|srbiji|srbiju)$/iu.test(text)) return 'COUNTRY';
  if (namedRegion.test(text) && (text === namedRegion.exec(text)?.[0]?.trim() ||
    /(?:^|[^\p{L}])(?:radim|idem|dolazim|prihvatam|poslovi|područje|teren)\s+(?:po|u|na)\s+(?:celoj\s+)?(?:vojvodini|vojvodina|šumadiji|šumadija|balkanu|balkan)(?=$|[^\p{L}])/iu.test(text))) return 'REGION';
  if (/(?:^|[^\p{L}])(?:više|dva|tri|nekoliko)\s+gradova(?=$|[^\p{L}])/iu.test(text)) return 'MULTI_LOCALITY';
  if (cityDistancePair.test(text) || workCorridor.test(text) || routeCorridor.test(text)) return 'MULTI_LOCALITY';
  const lowerPair = knownCityPair.exec(text);
  if (lowerPair && knownCityId(lowerPair[1]) !== knownCityId(lowerPair[2])) return 'MULTI_LOCALITY';
  const joined = pair.exec(text), listed = commaPair.exec(text);
  if (joined && !areaCommandWords.has(joined[1].trim().toLocaleLowerCase('sr'))
    && !/^(?:Bosna|Bosni)$/iu.test(joined[1]) && !/^(?:Hercegovina|Hercegovini)$/iu.test(joined[2])
    && !country.test(joined[1]) && !country.test(joined[2])
    && !namedRegion.test(joined[1]) && !namedRegion.test(joined[2])) return 'MULTI_LOCALITY';
  if (listed && !areaCommandWords.has(listed[1].trim().toLocaleLowerCase('sr'))
    && !country.test(listed[1]) && !country.test(listed[2])
    && !namedRegion.test(listed[1]) && !namedRegion.test(listed[2])) return 'MULTI_LOCALITY';
  if (surroundings.test(text) && !distance.test(text)) return 'LOCALITY_NEEDS_DISTANCE';
  return 'NONE';
}

/** Pure, post-provider guard. All returned patches still pass the DB validator. */
export function guardWorkerAreaOutput(output, userText, context) {
  // REVIEW/BLOCK intentionally freeze the DB candidate. Never downgrade them
  // to CLARIFY, which would make an otherwise ignored patch writable.
  if (!['ALLOW', 'CLARIFY'].includes(output.safety)) return output;
  // Owner, 23.11.2026: Gemini understands where the person works and sends the complete area list (areaRequests).
  // The server never builds or corrects areas from the person's words; the resolver checks every entry (a known
  // region code, a real place in Serbia, a distance of 1–200 km) and asks when a place cannot be found.
  const patch = { ...output.patch };
  // The legacy single location is never written next to the area list.
  delete patch.location;
  const requests = Array.isArray(patch.areaRequests) ? patch.areaRequests : null;
  if (requests && requests.length > WORKER_AREA_LIMIT) {
    delete patch.areaRequests;
    // A newly composed bio may repeat a rejected area even when its wording
    // evades the bounded area recognizer. Keep only an unchanged owned bio.
    if (typeof patch.bio === 'string' && patch.bio !== context?.candidate?.bio) delete patch.bio;
    return { ...output, safety: 'CLARIFY', patch,
      assistantMessage: `Profil može da sadrži najviše ${WORKER_AREA_LIMIT} mesta. Možete navesti i celu regiju, na primer celu Vojvodinu. Koja mesta želite da zadržite?` };
  }
  // Provenance of a distance: the kilometres were said in this message or are already in the owned area.
  const owned = Array.isArray(context?.candidate?.workAreas) ? context.candidate.workAreas : [];
  const saidNumber = value => new RegExp(`(?:^|[^\\p{N}])${value}(?=$|[^\\p{N}])`, 'u').test(String(userText ?? ''));
  // The old prefix comparison could reuse a radius belonging to a different
  // locality (e.g. Bački Petrovac and Bački Petrovčić are not interchangeable).
  // Use the same exact canonical identity as the resolver, never a guessed stem.
  const ownedRadius = area => {
    const key = workerAreaCityKey(area.query);
    if (!key) return false;
    const matches = owned.filter(own => own?.countryCode === area.countryCode
      && workerAreaCityKey(own.city) === key);
    return matches.length === 1 && matches[0].kind === 'RADIUS' && matches[0].radiusKm === area.radiusKm;
  };
  const unsourcedRadius = requests?.some(area => area?.kind === 'RADIUS' && Number.isInteger(area.radiusKm)
    && !saidNumber(area.radiusKm) && !ownedRadius(area));
  if (unsourcedRadius) {
    delete patch.areaRequests;
    // The entire proposed area list was withheld. A new biography based on it
    // cannot be admitted as an independent fact; other patch fields survive.
    if (typeof patch.bio === 'string' && patch.bio !== context?.candidate?.bio) delete patch.bio;
    return { ...output, safety: 'CLARIFY', patch,
      assistantMessage: 'Do koliko kilometara Vam odgovara da putujete?' };
  }
  // Areas live only in the area list. A bio sentence of Gemini's that claims an area is left out of the bio;
  // unchanged sentences the person already owns stay as they are.
  // A complete verbatim user-authored description is not Gemini inventing
  // territory. Keep it as description only; the resolver/typed area list
  // still exclusively owns work coverage. Rejected area lists above and in
  // the resolver still withhold coupled bio edits.
  if (typeof patch.bio === 'string' && patch.bio.trim() !== String(userText ?? '').trim()) {
    const splitSentences = value => String(value ?? '').trim().split(/(?<=[.!?])\s+/u);
    const authoredSentences = new Set([
      ...splitSentences(context?.candidate?.bio),
      ...splitSentences(userText),
    ]);
    // A complete, verbatim user-authored sentence is descriptive evidence,
    // even when the turn also requests an unrelated service edit. This
    // never grants area authority; rejected structured changes above and
    // downstream still withhold the coupled biography.
    const sentences = splitSentences(patch.bio);
    let affected = false;
    const admittedSentences = sentences.map(sentence => {
      if (authoredSentences.has(sentence) || !bioAreaClaim(sentence)) return sentence;
      affected = true;
      return scrubAreaBio(sentence);
    });
    if (affected) {
      const safeBio = admittedSentences.filter(Boolean).join(' ');
      if (safeBio) patch.bio = safeBio; else delete patch.bio;
    }
  }
  return { ...output, patch };
}
