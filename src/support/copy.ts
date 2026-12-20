import type { Translator } from '@/i18n'
import type { Action, Entry, PublicReason, Reason, Status, TargetKind, Topic } from './model'

export function publicReasonLabel(code: PublicReason,t: Translator) {
  switch (code) {
    case 'ABUSE': return t('Uznemiravanje ili vređanje')
    case 'PERSONAL_DATA': return t('Otkrivanje privatnih podataka')
    case 'SPAM': return t('Neželjene ili ponovljene poruke')
    case 'DANGER': return t('Ugrožavanje bezbednosti')
    case 'DECEPTION': return t('Obmanjujući sadržaj')
  }
}

export function effectLabel(kind: TargetKind,t: Translator) {
  switch (kind) {
    case 'ASSISTANT': return t('Ova odluka ne menja vidljivost tuđeg sadržaja.')
    case 'PERSON': return t('Javni profil i fotografija se skrivaju. Pristup nalogu ostaje.')
    case 'TASK': return t('Zadatak se uklanja iz pretrage i ne prima nove prijave.')
    case 'MESSAGE': return t('Poruka i njen prilog se skrivaju.')
    case 'QUESTION': return t('Pitanje se skriva zajedno sa odgovorom.')
    case 'ANSWER': return t('Odgovor se skriva. Pitanje ostaje vidljivo.')
    case 'REVIEW': return t('Ocena se skriva i izuzima iz proseka.')
    case 'AGREEMENT': return t('Kontakt se ograničava. Završetak, prigovor i prekid ostaju dostupni.')
  }
}

export function topicLabel(topic: Topic, t: Translator) {
  switch (topic) {
    case 'SERVICE': return t('Pomoć oko usluge')
    case 'TECHNICAL': return t('Problem u aplikaciji')
    case 'REPORT': return t('Prijava sadržaja')
    case 'SAFETY': return t('Bezbednost')
    case 'PRIVACY': return t('Privatnost i moja prava')
  }
}

export function targetLabel(target: TargetKind, t: Translator) {
  switch (target) {
    case 'ASSISTANT': return t('Odgovor pomoćnika')
    case 'TASK': return t('Zadatak')
    case 'PERSON': return t('Profil')
    case 'AGREEMENT': return t('Dogovor')
    case 'MESSAGE': return t('Poruka')
    case 'QUESTION': return t('Javno pitanje')
    case 'ANSWER': return t('Javni odgovor')
    case 'REVIEW': return t('Ocena')
  }
}

export function statusLabel(status: Status, mine: boolean, t: Translator) {
  switch (status) {
    case 'RECEIVED': return t('Primljeno')
    case 'IN_REVIEW': return t('U razmatranju')
    case 'WAITING': return mine ? t('Potrebna je vaša dopuna') : t('Čeka se dopuna')
    case 'DECIDED': return t('Odluka je doneta')
    case 'APPEAL': return t('Žalba je primljena')
    case 'CLOSED': return t('Završeno')
  }
}

export function reasonLabel(reason: Reason,t: Translator) {
  switch (reason) {
    case 'RULE_BREACH': return t('Utvrđeno je kršenje pravila')
    case 'NO_BREACH': return t('Nema kršenja pravila')
    case 'RESOLVED': return t('Problem je rešen')
    case 'PRIVACY': return t('Zahtev za zaštitu podataka je prihvaćen')
    case 'INSUFFICIENT': return t('Nema dovoljno podataka')
  }
}

export function actionLabel(action: Action | 'create', t: Translator) {
  switch (action) {
    case 'create': return t('Obratite se podršci')
    case 'reply': return t('Odgovorite')
    case 'appeal': return t('Uložite žalbu')
    case 'request': return t('Zatražite dopunu')
    case 'decide': return t('Donesite odluku')
    case 'close': return t('Zatvorite predmet')
  }
}

export function entryLabel(item: Entry, mine: boolean, t: Translator) {
  switch (item.kind) {
    case 'OPEN': return t('Predmet je otvoren')
    case 'APPEAL': return t('Žalba je primljena')
    case 'REQUEST': return t('Podrška traži dopunu')
    case 'CLAIM': return t('Podrška je preuzela predmet')
    case 'CLOSE': return t('Predmet je zatvoren')
    case 'DECIDE': return item.outcome === 'ACCEPTED' ? t('Prihvaćeno') : t('Odbijeno')
    case 'COMMENT': return item.role === 'AGENT' ? t('Podrška') : mine ? t('Vi') : t('Podnosilac')
  }
}
