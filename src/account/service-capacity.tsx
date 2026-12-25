import { useState, type ReactNode } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { useT } from '@/i18n'
import { T, Touch } from '@/ui/controls'
import { CaretDownIcon, CaretUpIcon } from '@/ui/icons'
import { color } from '@/ui/theme'
import { capacityConfirmed, capacityLabel, capacityStatement, knownCapacity, type DeclaredService } from './capacity'

export { capacityConfirmed, capacityLabel }

export function CapacityDeclaration({services}: {services: readonly DeclaredService[]}) {
  const t = useT()
  return <T tone="small" ink={capacityConfirmed(services) ? color.secondary : color.amber}
    testID="capacity-declaration">{capacityStatement(services,t)}</T>
}

export function CapacityBadge({capacity,own=false}: {capacity:unknown;own?:boolean}) {
  const t = useT()
  return <T tone="detail" style={[s.badge,!knownCapacity(capacity) && s.unknown]}>
    {own && capacity==='PRIVATE' ? t('Privatno lice') : capacityLabel(capacity,t,own)}
  </T>
}

function Explanation({label,children,testID,summary}: {label:string;children:ReactNode;testID:string;summary?:ReactNode}) {
  const [open,expand] = useState(false)
  const Arrow = open ? CaretUpIcon : CaretDownIcon
  return <View>
    <Touch quiet onPress={()=>expand(!open)} testID={testID} style={s.toggle}
      accessibilityState={{expanded:open}}>
      <T tone="detail" ink={color.green} style={s.shrink}>{label}</T>
      <Arrow size={16} color={color.green}/>
    </Touch>
    {summary}
    {open && <View style={s.help}>{children}</View>}
  </View>
}

export function CapacityHelp() {
  const t=useT()
  return <Explanation label={t('Ko se smatra trgovcem?')} testID="capacity-help">
    <T tone="detail" muted>{t('I fizičko lice je trgovac kada uslugu nudi poslovno ili u druge komercijalne svrhe. Isto važi kada radite u ime ili za račun trgovca. Za svaku uslugu navedite kako je zaista pružate.')}</T>
  </Explanation>
}

function TraderDetails() {
  const t=useT()
  return <>
    <T tone="detail">{t('Ime i poslovni kontakt trgovca, obim usluge, rok, ukupna cena ili obračun, dodatni troškovi, plaćanje, reklamacije i uslovi odustanka.')}</T>
    <T tone="detail" muted>{t('Posle izbora trgovac može da pošalje ove podatke u privatnom razgovoru, pre ugovaranja usluge.')}</T>
  </>
}

type AgreementPerson = { person: ReactNode; named: boolean }

// The profile and declaration are separate targets. An expanded explanation
// uses the full width and never becomes part of the profile link.
function AgreementDisclosure({agreement,mine,label,value,children}: {
  agreement:AgreementPerson;mine:boolean;label:string;value:string;children:ReactNode
}) {
  const t=useT()
  const [open,expand]=useState(false)
  const {width,fontScale}=useWindowDimensions()
  const stacked=!agreement.named || width/Math.max(1,fontScale)<340
  const Arrow=open?CaretUpIcon:CaretDownIcon
  return <View testID="provider-disclosure">
    <View style={!stacked && s.pair}>
      <View style={!stacked && s.person}>{agreement.person}</View>
      <Touch quiet testID="provider-info" accessibilityLabel={label} accessibilityState={{expanded:open}}
        onPress={()=>expand(!open)} style={[s.toggle,s.entry,!stacked && s.aside,!stacked && !mine && s.byName]}>
        <View style={s.shrink}>
          {mine && <T tone="small" muted style={s.right}>{t('Vaša izjava')}</T>}
          <T tone="small" ink={color.green} style={s.right}>{agreement.named || mine ? value : label}</T>
        </View>
        <Arrow size={16} color={color.green}/>
      </Touch>
    </View>
    {open && <View style={s.help}>{children}</View>}
  </View>
}

// This is the statement attached to the application. A subsequent profile
// change must never replace it or silently decide a missing declaration.
export function ProviderDisclosure({capacity,selecting=false,mine=false,compact=false,agreement}: {
  capacity:unknown;selecting?:boolean;mine?:boolean;compact?:boolean;agreement?:AgreementPerson
}) {
  const t = useT()
  const trader=capacity==='BUSINESS'
  const status=agreement && !selecting && capacity==='PRIVATE' ? t('Privatno lice') : capacityLabel(capacity,t,mine)
  const label=t(mine?'Vaša izjava · {status}':'Izjava izvršioca · {status}',{status})
  if (!knownCapacity(capacity)) return agreement ? <View style={{gap:6}}>
    {agreement.person}
    <T tone="small" ink={color.amber}>{label}</T>
  </View> : <CapacityBadge capacity={capacity}/>
  const rights=!mine && <T tone="detail">{trader ?
    t('Ako uslugu naručujete za lične potrebe, imate prava potrošača prema trgovcu.') :
    t('Ako izvršilac zaista ne nastupa kao trgovac, na ovu uslugu se ne primenjuje Zakon o zaštiti potrošača.')}</T>
  const advice=trader && <T tone="detail">{mine ?
    t('Pre nego što se potrošač obaveže, sami mu dostavite podatke o sebi, usluzi, ceni i njegovim pravima.') :
    t('Pre ugovaranja usluge proverite podatke o trgovcu, uslovima i svojim pravima.')}</T>
  const info=<>
    {!selecting && rights}
    {mine && <T tone="detail">{t('I fizičko lice je trgovac kada uslugu nudi poslovno ili u druge komercijalne svrhe. Isto važi kada radite u ime ili za račun trgovca. Za svaku uslugu navedite kako je zaista pružate.')}</T>}
    {advice}
    {trader && <TraderDetails/>}
    <T tone="detail" muted>{t('USKOČI omogućava povezivanje i razgovor. Izvršilac pruža uslugu i odgovara za svoj rad.')}</T>
  </>
  if (agreement && !selecting) return <AgreementDisclosure agreement={agreement} mine={mine}
    label={label} value={status}>{info}</AgreementDisclosure>
  return <View style={!compact && s.status} testID="provider-disclosure">
    <Explanation label={label} testID="provider-info" summary={selecting && rights}>{info}</Explanation>
  </View>
}

const s=StyleSheet.create({
  badge:{alignSelf:'flex-start',flexShrink:1,color:color.green,backgroundColor:color.tint,
    paddingHorizontal:10,paddingVertical:4,borderRadius:12,overflow:'hidden'},
  unknown:{backgroundColor:color.warm,color:color.amber},
  toggle:{alignSelf:'flex-start',minHeight:44,flexDirection:'row',alignItems:'center',gap:6},
  pair:{flexDirection:'row',alignItems:'center',gap:10},
  person:{flex:1,minWidth:0},
  entry:{alignSelf:'flex-end',minWidth:44,maxWidth:'100%'},
  aside:{alignSelf:'flex-start',maxWidth:'38%'},
  byName:{paddingBottom:10},
  right:{textAlign:'right'},
  shrink:{flexShrink:1},
  help:{paddingTop:5,paddingBottom:8,gap:7},
  status:{paddingHorizontal:14,paddingVertical:6,borderRadius:16,backgroundColor:color.wash},
})
