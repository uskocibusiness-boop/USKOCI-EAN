import type { Translator } from '@/i18n'
import type { Action, Detail, Entry, PublicReason, Reason, Status, Summary, TargetKind, Topic } from './model'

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

function openingLabel(opening: Summary['initialNotice'], t: Translator) {
  if (opening?.version === 1) {
    if (opening.kind === 'WARN') return t('Upozorenje podrške')
    if (opening.kind === 'SUSPEND') return t('Obaveštenje o ograničenju naloga')
  }
  return t('Poruka podrške')
}

export function statusLabel(status: Status, mine: boolean, t: Translator,
  item: Pick<Summary,'topic'|'version'|'initialNotice'>) {
  switch (status) {
    case 'RECEIVED': return t('Primljeno')
    case 'IN_REVIEW': return t('U razmatranju')
    case 'WAITING':
      if (item.topic === 'SERVICE' && item.version === 1) return openingLabel(item.initialNotice,t)
      return mine ? t('Potrebna je vaša dopuna') : t('Čeka se dopuna')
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

export function entryLabel(item: Entry, mine: boolean, t: Translator,
  detail: Pick<Detail,'topic'|'notice'|'initialNotice'>) {
  switch (item.kind) {
    case 'OPEN': return t('Predmet je otvoren')
    case 'APPEAL': return t('Žalba je primljena')
    case 'REQUEST':
      return detail.topic === 'SERVICE' && item.role === 'AGENT' && item.version === 1
        ? openingLabel(detail.initialNotice,t) : t('Podrška traži dopunu')
    case 'CLAIM': return t('Podrška je preuzela predmet')
    case 'CLOSE': return t('Predmet je zatvoren')
    case 'DECIDE':
      if (detail.notice && item.version === 1) {
        const opening=detail.initialNotice
        const title=t('Ograničenje je uvedeno.')
        return opening?.version === 1 && (opening.kind === 'WARN' || opening.kind === 'SUSPEND')
          ? title+' '+openingLabel(opening,t) : title
      }
      if (!item.outcome) return t('Odluka je doneta')
      if (detail.notice) return item.outcome === 'ACCEPTED' ? t('Ograničenje je ukinuto.') : t('Ograničenje ostaje.')
      return item.outcome === 'ACCEPTED' ? t('Prihvaćeno') : t('Odbijeno')
    case 'COMMENT': return item.role === 'AGENT' ? t('Podrška') : mine ? t('Vi') : t('Podnosilac')
  }
}
