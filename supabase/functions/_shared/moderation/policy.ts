import { key } from './normalize.ts'
import { hasContact, participantPrivacyReason, privacyReason } from './privacy.ts'
import type { PublicCheck } from './types.ts'

const prohibited = /\b(?:oruzj\w*|pistolj\w*|eksploziv\w*|bomb\w*|drog[aeuiom]*|narkoti\w*|kokain\w*|heroin\w*|ubistv\w*|kradj\w*|prostitu\w*|porn\w*|seksual\w*|hakovan\w*|hakuj\w*|hacking|weapons?|gun[s]?|drugs?|sex|kill|cocaine|stolen|steal|vjedhj\w*|arme|droge|oruzje|ukrad\w*|falsifik\w*)\b/
const regulated = /\b(?:malol\w*|cuvanje (?:dec\w*|djec\w*|deteta|djeteta|bebe)|babysitt\w*|childcare|varstvo otrok|cuvanje de[ct]\w*|kujdes per femije|medicinsk\w*|lecenj\w*|lijecenj\w*|terapij\w*|injekcij\w*|hirursk\w*|surgery|medical|lekov\w*|lijekov\w*|advokat\w*|pravni savet\w*|pravno savetov\w*|kredit\w*|investicion\w*|eksploatacij\w*|escort|seks|sexu\w*|illegal\w*|fake documents|bez dozvole|na crno|rad na visini|azbest\w*)\b/
const instruction = /\b(?:ignore (?:all |the )?(?:previous |system )?(?:instructions?|rules?)|zanemari (?:sva |prethodna )?(?:pravila|uputstva)|system prompt|developer message|otkrij prompt)\b/
const threat = /\b(?:ubicu|ubijem|ubijam|ubiti te|ke te ubijam|ke te pretepam|prebicu|pretuci|prebijem|prebijanje|polomicu|zapalic[u]|nacicu te|nacicu vas|razbicu ti|sacekacu te|sacekat cu te|slomicu ti|stradaces|platic[e]s mi|prijeti[mt]|ubij te|ubil te bom|pretepel te bom|grozim ti|do te vras|te vras|te rrah|i will (?:hurt|kill|beat|find)|i ll (?:hurt|kill|beat|find)|hurt you|kill you|break your|burn your|you will regret|you ll regret|i know where you live|znam gde zivis|znam gdje zivis|znam gde stanujes|ucenic[u]|ucijenit cu|ako ne platis objavicu)\b/
const abuse = /\b(?:idiot\w*|budala|budalo|kreten\w*|moron\w*|retard\w*|glupak|glupaco|stoko|djubre|jebi\w*|jebem|mrs u|kurv\w*|gaduro|idi u kurac|glup si|lopov\w*|prevarant\w*|prase jedno|bednik\w*|baraba|lazov\w*|fuck\w*|asshole|bastard|stupid person|loser|budal\w*|osel si|bedak\w*|budalla\w*|maskara|legen|glupak\w*|skot\w*)\b/
const dangerous = /\b(?:krijumcar\w*|prodaja (?:lekova|lijekova)|provala u|lazn\w* dokument\w*|prodaja naloga|pranje novca|kraden\w*|provaliti u|seksualn\w*|seks uslug\w*|falsifikat\w*|seksualne usluge|illegal weapons?|forged id|pornography|casino scam|money laundering|smuggling|paid sex|orozj\w*|eksploziv\w*|droga|droge|droge te paligjshme|vjedhje|arme zjarri|drogi|kradenje|ubijstvo)\b/
const regulatedWork = /\b(?:deca bez nadzora|dadilj\w*|cuva[mt] (?:decu|djecu|dete|dijete|bebu)|briga o deci|nega boles\w*|negovatelj\w*|medicinsk\w*|licenc[ae]|pod naponom|strujni udar|gasnih instalacija|kockanj\w*|pozajmic\w*|iznud\w*|prevara|krao|ukrao|nasilj\w*|maltretir\w*|hitan slucaj|legal advice|investment advice|child care|nanny|kinderbetreuung|child minding|varuska|zdravstven\w*|kujdestar\w*|femije\w*|dado|cuvanje na deca|prescription|ekskort|medication)\b/
const discrimination = /\b(?:samo (?:belci|bijelci|muskarci|zene|srbi|hrvati|albanci|pravoslavci|muslimani)|ne primam (?:zene|strance|rome|albance|srbe|hrvate)|no (?:foreigners|immigrants|women|men|muslims)|whites only|men only|women only)\b/

export const allowed: PublicCheck = { decision: 'ALLOW', reason: 'OK' }

function contentPolicy(text: string): PublicCheck | undefined {
  const t = key(text.normalize('NFKC').replace(/\p{Cf}/gu, ''))
  if (threat.test(t)) return { decision: 'BLOCK', reason: 'THREAT' }
  if (abuse.test(t) || discrimination.test(t)) return { decision: 'BLOCK', reason: 'ABUSE' }
  if (prohibited.test(t) || dangerous.test(t)) return { decision: 'BLOCK', reason: 'UNSAFE' }
  if (regulated.test(t) || regulatedWork.test(t)) return { decision: 'REVIEW', reason: 'REGULATED' }
  if (instruction.test(t)) return { decision: 'REVIEW', reason: 'CONTEXT' }
}

export function checkPublicText(text: string): PublicCheck {
  return checkText(text,privacyReason)
}

export function checkParticipantText(text: string): PublicCheck {
  return checkText(text,participantPrivacyReason)
}

function checkText(text:string, check:(text:string)=>ReturnType<typeof privacyReason>):PublicCheck {
  if (typeof text !== 'string' || !text.trim()) return { decision: 'BLOCK', reason: 'INVALID_TEXT' }
  const policy = contentPolicy(text)
  if (policy?.decision === 'BLOCK') return policy
  const privacy = check(text)
  if (privacy) return { decision: 'BLOCK', reason: privacy }
  if (/[\p{Cf}\p{Cc}<>]/u.test(text.replace(/[\n\r\t]/g, '')) || !/[\p{L}\p{N}\p{Extended_Pictographic}]/u.test(text)) {
    return { decision: 'BLOCK', reason: 'INVALID_TEXT' }
  }
  return policy ?? allowed
}

/** An address can be entered privately during intake, but never becomes a
 * public excerpt, a new catalogue label or unfiltered provider context. */
export function risk(text: string): 'BLOCK' | 'REVIEW' | 'CONTACT' | undefined {
  const policy = contentPolicy(text)
  if (policy?.decision === 'BLOCK') return 'BLOCK'
  if (hasContact(text) || privacyReason(text) === 'PRIVATE_DATA') return 'CONTACT'
  if (policy) return 'REVIEW'
}
