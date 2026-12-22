import { StyleSheet, View } from 'react-native'
import { ImageIcon, MicrophoneIcon } from '@/ui/icons'
import { useT } from '@/i18n'
import { MediaPhoto } from '@/media'
import { T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import { voiceTime, type Reply } from './reply'

export function Quote({reply,partner,onPress,testID,short}:{
  reply:Reply; partner:string|null; onPress?:()=>void; testID?:string; short?:boolean
}) {
  const t=useT()
  if (!reply.available) return <View testID={testID} style={s.missing}>
    <T tone="small" muted numberOfLines={short?1:undefined}>{t('Izvorna poruka više nije dostupna.')}</T>
  </View>
  const image=reply.kind==='MESSAGE_PHOTO'
  const voice=reply.kind==='MESSAGE_VOICE'
  const who=reply.mine?t('Vi'):partner || t('Bivši korisnik')
  const description=voice ? [t('Glasovna poruka'),voiceTime(reply.durationMs)].filter(Boolean).join(' · ') :
    image?t('Fotografija'):reply.text?.replace(/\s+/g,' ').trim()
  const label=who+', '+description
  if (short) return <View accessible accessibilityLabel={label} testID={testID} style={s.quote}>
    <T muted tone="detail" numberOfLines={1} style={s.shrink}>{description}</T>
  </View>
  const Icon=image?ImageIcon:voice?MicrophoneIcon:null
  const body=<View style={s.quote}>
    <View style={s.col}>
      <T tone="label" ink={color.green} numberOfLines={1}>{who}</T>
      <View style={s.line}>
        {Icon && <Icon size={15} color={color.secondary}/>}
        <T tone="detail" muted style={s.shrink} numberOfLines={2}>{description}</T>
      </View>
    </View>
    {image && reply.mediaId && <MediaPhoto key={reply.mediaId} mediaId={reply.mediaId}
      label={t('Fotografija')} style={s.thumbnail}/>}
  </View>
  if (!onPress) return <View accessible accessibilityLabel={label} testID={testID}>{body}</View>
  return <Touch quiet testID={testID} onPress={onPress}
    accessibilityLabel={t('Prikažite izvornu poruku')+', '+label}>{body}</Touch>
}

const s=StyleSheet.create({
  quote:{borderLeftWidth:3,borderColor:color.green,paddingLeft:9,paddingRight:5,paddingVertical:5,
    borderRadius:9,flexDirection:'row',gap:8,alignItems:'center',minHeight:48,backgroundColor:color.paper},
  col:{flexGrow:1,flexShrink:1,minWidth:70,gap:1},
  line:{flexDirection:'row',alignItems:'center',gap:4},
  shrink:{flexShrink:1},
  thumbnail:{width:44,height:44,borderRadius:7},
  missing:{borderRadius:9,borderLeftWidth:3,borderColor:color.strongLine,
    paddingHorizontal:9,paddingVertical:7,backgroundColor:color.wash},
})
