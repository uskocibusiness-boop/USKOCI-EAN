import { useState, type ReactNode } from 'react'
import { StyleSheet, View } from 'react-native'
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
    {capacityLabel(capacity,t,own)}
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

export function TraderAdvice() {
  const t=useT()
  return <View style={s.disclosure} testID="trader-advice">
    <T tone="detail">{t('Pre nego što se potrošač obaveže, sami mu dostavite podatke o sebi, usluzi, ceni i njegovim pravima.')}</T>
    <Explanation label={t('Koji podaci su važni?')} testID="trader-info">
      <TraderDetails/>
    </Explanation>
  </View>
}

// This is the statement attached to the application. A subsequent profile
// change must never replace it or silently decide a missing declaration.
export function ProviderDisclosure({capacity,selecting=false,mine=false,compact=false,active=false}: {
  capacity:unknown;selecting?:boolean;mine?:boolean;compact?:boolean;active?:boolean
}) {
  const t = useT()
  if (!knownCapacity(capacity)) return <CapacityBadge capacity={capacity}/>
  const label=t(mine?'Vaša izjava · {status}':'Izjava izvršioca · {status}',{status:capacityLabel(capacity,t,mine)})
  const trader=capacity==='BUSINESS'
  const rights=!mine && <T tone="detail">{trader ?
    t('Ako uslugu naručujete za lične potrebe, imate prava potrošača prema trgovcu.') :
    t('Ako izvršilac zaista ne nastupa kao trgovac, na ovu uslugu se ne primenjuje Zakon o zaštiti potrošača.')}</T>
  const advice=trader && <T tone="detail">{mine ?
    t('Pre nego što se potrošač obaveže, sami mu dostavite podatke o sebi, usluzi, ceni i njegovim pravima.') :
    t('Pre ugovaranja usluge proverite podatke o trgovcu, uslovima i svojim pravima.')}</T>
  return <View style={!compact && s.status} testID="provider-disclosure">
    <Explanation label={label} testID="provider-info" summary={selecting ? rights : active && advice}>
      {!selecting && rights}
      {mine && <T tone="detail">{t('I fizičko lice je trgovac kada uslugu nudi poslovno ili u druge komercijalne svrhe. Isto važi kada radite u ime ili za račun trgovca. Za svaku uslugu navedite kako je zaista pružate.')}</T>}
      {!active && advice}
      {trader && <TraderDetails/>}
      <T tone="detail" muted>{t('USKOČI omogućava povezivanje i razgovor. Izvršilac pruža uslugu i odgovara za svoj rad.')}</T>
    </Explanation>
  </View>
}

const s=StyleSheet.create({
  badge:{alignSelf:'flex-start',flexShrink:1,color:color.green,backgroundColor:color.tint,
    paddingHorizontal:10,paddingVertical:4,borderRadius:12,overflow:'hidden'},
  unknown:{backgroundColor:color.warm,color:color.amber},
  toggle:{alignSelf:'flex-start',minHeight:44,flexDirection:'row',alignItems:'center',gap:6},
  shrink:{flexShrink:1},
  help:{paddingTop:5,paddingBottom:8,gap:7},
  status:{paddingHorizontal:14,paddingVertical:6,borderRadius:16,backgroundColor:color.wash},
  disclosure:{gap:6,padding:14,borderRadius:16,backgroundColor:color.wash},
})
