import { useEffect, useRef, useState } from 'react'
import { Keyboard, StyleSheet, View } from 'react-native'
import { useVisit } from '@/account/shared'
import { explain } from '@/data/errors'
import { useCommand } from '@/data/requests'
import { Failure } from '@/data/rpc'
import { useT } from '@/i18n'
import { discardMedia, MediaPhoto, PhotoButton } from '@/media'
import { Button, Check, Field, LinkButton, Notice, T, Touch } from '@/ui/controls'
import { CaretDownIcon, CaretUpIcon, CheckCircleIcon, CircleIcon, ShieldCheckIcon } from '@/ui/icons'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { actionLabel, effectLabel, publicReasonLabel, reasonLabel, targetLabel, topicLabel } from './copy'
import {
  outcome, publicReasons, reasons, topics, validText,
  type ActiveDraft, type PublicReason, type Reason, type Report, type Topic,
} from './model'

type Draft = { action: 'create'; target: Report } | ActiveDraft
type Props = {
  draft: Draft; blocked: boolean; stale?: boolean; onClose: () => void; onSent: (id: string) => void
}

export function Editor({ draft, blocked, stale, onClose, onSent }: Props) {
  const t = useT()
  const visit = useVisit()
  const command = useCommand()
  const [topic,setTopic] = useState<Topic>(draft.action === 'create' ? draft.target.topic ?? 'SERVICE' : draft.item.topic)
  const [choosing,setChoosing] = useState(false)
  const reportingReply = draft.action === 'create' && draft.target.kind === 'ASSISTANT'
  const [text,setText] = useState(() => reportingReply ? t('Prijavljujem neprimeren odgovor pomoćnika.') : '')
  const [reason,setReason] = useState<Reason>()
  const [basis,setBasis] = useState<PublicReason>()
  const [ack,setAck] = useState(false)
  const [photo,setPhoto] = useState<string>()
  const [uploading,setUploading] = useState(false)
  const disposable = useRef<string | undefined>(undefined)
  useEffect(() => () => {
    const id = disposable.current
    if (id) void discardMedia(id).catch(() => {})
  },[])
  const own = draft.action === 'create' || draft.item.mine
  const action = draft.action
  const target = draft.action === 'create' ? draft.target.kind : draft.item.targetKind
  const closeOnly = action === 'close'
  const decide = action === 'decide'
  const flags = draft.action === 'create' ? undefined : draft.item
  const enforcing = reason === 'RULE_BREACH' || (reason === 'PRIVACY' && flags?.ownPrivacy)
  const showPhoto = own && !closeOnly && !decide && !reportingReply
  const uncertain = command.error instanceof Failure && command.error.uncertain
  const changed = stale || (command.error instanceof Failure && command.error.code === 'STALE')
  const locked = command.pending || uncertain
  const code = command.error instanceof Failure ? command.error.code : ''
  const problem = code === 'REPORT_EXISTS' && reportingReply ? t('Ovaj odgovor ste već prijavili.')
    : code === 'REPORT_EXISTS' ? t('Prijava je već otvorena. Dopunite je u svojim predmetima.')
    : code === 'TARGET_CHANGED' ? t('Sadržaj se promenio. Ograničenje nije primenjeno.') : explain(t,command.error)
  const valid = validText(action,text,photo) && (!decide || (!!reason && ack &&
    reasons(topic,target,flags).includes(reason) && (reason !== 'RULE_BREACH' || !!basis)))
  const disabled = uploading || !valid || blocked || (!!changed && !uncertain)
  const compose = action === 'create' && !reportingReply
  const label = reportingReply ? t('Prijavite odgovor pomoćnika') : compose && target ?
    [t('Podrška'),targetLabel(target,t)].join(' · ') : actionLabel(action,t)
  const topicName = (value: Topic) => value === 'REPORT' && target === 'PERSON' ? t('Prijava korisnika')
    : value === 'REPORT' && target === 'AGREEMENT' ? t('Problem u dogovoru') : topicLabel(value,t)
  const choose = (value: Topic) => {
    if (locked || uploading) return
    setChoosing(false)
    if (topic === value) return
    setTopic(value)
    command.clear()
  }
  const Caret = choosing ? CaretUpIcon : CaretDownIcon
  const send = async () => {
    if (disabled || command.pending) return
    setChoosing(false)
    const current = visit()
    // The outcome may be uncertain. Never discard media after sending until
    // the server has explicitly rejected the command. Abandoned files expire.
    disposable.current = undefined
    const body = draft.action === 'create' ? { topic, ...draft.target.fields }
      : { caseId: draft.item.id, version: draft.item.version }
    const result = await command.run('support.' + action,{
      ...body, ...(text.trim() && { text: text.normalize('NFC').trim() }), ...(photo && { mediaId: photo }),
      ...(decide && reason && { reason, outcome: outcome(reason), confirmed: ack }),
      ...(reason === 'RULE_BREACH' && { basis }),
    },['support.inbox','support.queue','support.get'])
    if (result && current()) onSent(result.id)
  }
  const remove = () => {
    if (locked || uploading) return
    if (photo) void discardMedia(photo).catch(() => {})
    disposable.current = undefined
    setPhoto(undefined)
  }
  const hint = action === 'appeal' ? t('Navedite zašto tražite da druga osoba preispita odluku. Najmanje 5 znakova.')
    : decide ? t('Objasnite odluku podnosiocu u najmanje 12 znakova. Ne navodite lične podatke drugih osoba.')
    : compose ? t('Najmanje 5 znakova. Izostavite lozinke i kodove.')
    : undefined
  const prompt = topic === 'SERVICE' || topic === 'PRIVACY' ? t('Kako možemo da pomognemo?') : t('Opišite šta se dogodilo')
  return <Sheet title={label} visible keyboard onClose={() => { if (!command.pending) onClose() }} testID="support-editor"
    footer={<>
      <Notice text={uncertain ? t('Ishod slanja nije potvrđen. Ponovite isti zahtev ili proverite svoje predmete.')
        : changed ? t('Podaci su se promenili. Osvežite prikaz pre potvrde.') : problem} />
      <Button label={uncertain ? t('Pokušajte ponovo') : closeOnly ? label : t('Pošaljite')}
        loading={command.pending} disabled={disabled}
        onPress={() => void send()} testID="support-send" />
    </>}>
    {reportingReply && <T tone="detail" muted>
      {t('Podrška dobija do 600 znakova odgovora i vašu poruku. Ostatak razgovora se ne prilaže.')}
    </T>}
    {compose && <>
      <View>
        <Touch quiet style={[s.row,s.topic]} testID="support-topic" disabled={locked || uploading}
          accessibilityLabel={t('Tema zahteva')} accessibilityValue={{text:topicName(topic)}}
          accessibilityState={{expanded:choosing}} onPress={() => {
            if (locked || uploading) return
            Keyboard.dismiss()
            setChoosing(open => !open)
          }}>
          <T tone="action" ink={color.green} style={s.flex}>{choosing ? t('Tema zahteva') : topicName(topic)}</T>
          <Caret size={21} color={color.green}/>
        </Touch>
        {choosing && <View accessibilityRole="radiogroup" accessibilityLabel={t('Tema zahteva')}>
          {topics(target).map(value => {
            const checked=value===topic
            return <Touch key={value} quiet style={s.row} testID={'support-topic-'+value}
              accessibilityRole="radio" accessibilityLabel={topicName(value)} accessibilityState={{checked}}
              disabled={locked || uploading} onPress={() => choose(value)}>
              <T style={s.flex} tone={checked ? 'action' : 'body'} ink={checked ? color.green : color.ink}>
                {topicName(value)}
              </T>
              {checked ? <CheckCircleIcon size={23} weight="fill" color={color.green}/> :
                <CircleIcon size={23} color={color.strongLine}/>}
            </Touch>
          })}
        </View>}
      </View>
      {topic === 'SAFETY' && <Notice kind="warning" text={t('Ako ste u neposrednoj opasnosti, pozovite lokalnu hitnu službu.')} />}
      {topic === 'REPORT' && <View style={s.private}>
        <ShieldCheckIcon size={19} color={color.green}/>
        <T tone="small" muted style={s.flex}>{t('Prijavljena osoba ne vidi prijavu ni vaše podatke.')}</T>
      </View>}
      {topic === 'PRIVACY' && <T tone="small" muted>{t('Ovde možete tražiti ispravku ili uklanjanje svog sadržaja.')}</T>}
    </>}
    {closeOnly ? <T>{t('Posle zatvaranja ne možete dodavati poruke u ovaj predmet.')}</T> : <>
      {decide && <>
        <T tone="action">{t('Razlog odluke')}</T>
        {reasons(topic,target,flags).map(value => <Check key={value} checked={reason === value} disabled={locked}
          label={flags?.isNotice ? value === 'RESOLVED' ? t('Ukinite ograničenje') : t('Zadržite ograničenje')
            : reasonLabel(value,t)}
          onChange={() => { setReason(value); setAck(false); setBasis(undefined); command.clear() }} />)}
        {reason === 'RULE_BREACH' && <>
          <T tone="action">{t('Koji razlog će videti autor?')}</T>
          {publicReasons.map(value => <Check key={value} checked={basis === value} disabled={locked}
            label={publicReasonLabel(value,t)} onChange={() => { setBasis(value); setAck(false) }} />)}
        </>}
        {!!enforcing && target && <Notice kind="warning" text={effectLabel(target,t)} />}
        {reason === 'PRIVACY' && !flags?.ownPrivacy &&
          <Notice kind="info" text={t('Ova odluka ne menja vidljivost tuđeg sadržaja.')} />}
      </>}
      <Field multiline maxLength={3000} label={decide ? t('Obrazloženje') : t('Poruka')} hint={hint}
        hideLabel={compose} placeholder={compose ? prompt : undefined} accessibilityHint={hint}
        style={compose ? s.message : undefined} onFocus={() => setChoosing(false)}
        value={text} editable={!locked} testID="support-text" onChangeText={value => {
          if (locked) return
          setText(value)
          setAck(false)
          command.clear()
        }} />
      {decide && reason && <Check checked={ack} onChange={setAck} disabled={locked}
        label={flags?.isNotice ? reason === 'RESOLVED' ? t('Potvrđujem ukidanje ograničenja.') : t('Potvrđujem da ograničenje ostaje.')
          : outcome(reason) === 'ACCEPTED' ? t('Potvrđujem da prihvatam zahtev.') : t('Potvrđujem da odbijam zahtev.')} />}
      {showPhoto && (photo ? <>
        <MediaPhoto mediaId={photo} label={t('Fotografija uz poruku')} fit="contain" style={s.photo} />
        <LinkButton danger label={t('Uklonite fotografiju')} disabled={locked} onPress={remove} />
      </> : <PhotoButton kind="SUPPORT_PHOTO" disabled={locked} onBusyChange={setUploading}
        onReady={id => { disposable.current = id; setPhoto(id) }} />)}
    </>}
  </Sheet>
}

const s = StyleSheet.create({
  row: { flexDirection:'row', alignItems:'center', gap:10, minHeight:52, paddingHorizontal:14, paddingVertical:10 },
  topic: { borderRadius:15, backgroundColor:color.tint },
  flex: { flex:1 },
  private: { flexDirection:'row', alignItems:'flex-start', gap:7 },
  message: { minHeight:106, maxHeight:180 },
  photo: { width: '100%', height: 170, borderRadius: 14 },
})
