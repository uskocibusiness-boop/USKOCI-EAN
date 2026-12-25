import { useImperativeHandle, useRef, useState, type RefObject } from 'react'
import { ActivityIndicator, StyleSheet, View } from 'react-native'
import { useReducedMotion } from 'react-native-reanimated'
import Svg, { Path } from 'react-native-svg'
import { useT } from '@/i18n'
import { StopIcon, XIcon } from '@/ui/icons'
import { IconButton, T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'

export type VoiceMeter = RefObject<((level: number) => void) | null>

// Keep only measured peaks. One path changes at most 12 times per second,
// without rerendering the composer, transcript or conversation.
function Waveform({ meter, bars }: { meter: VoiceMeter; bars:number }) {
  const reduced = useReducedMotion()
  const [history, setHistory] = useState<number[]>(() => Array(bars).fill(0))
  const last = useRef(-Infinity)
  const peak = useRef(0)
  useImperativeHandle(meter, () => (value: number) => {
    if (reduced || !Number.isFinite(value)) return
    peak.current = Math.min(1, Math.max(value, peak.current))
    const now = performance.now()
    if (now - last.current < 85) return
    const level = peak.current
    last.current = now
    peak.current = 0
    setHistory(previous => [...previous.slice(1), level])
  }, [reduced])
  const path = history.map((level, i) => {
    const half = .5 + 15 * level
    return 'M' + (i*5+2.5) + ' ' + (18-half).toFixed(1) + 'v' + (2*half).toFixed(1)
  }).join('')
  return <View style={s.wave} importantForAccessibility="no-hide-descendants" accessibilityElementsHidden>
    <Svg viewBox={'0 0 '+(bars*5)+' 36'} width="100%" height={36} preserveAspectRatio="none">
      <Path d={path} stroke={color.green} strokeWidth={3} strokeLinecap="round"/>
    </Svg>
  </View>
}

const clock = (seconds: number) => Math.floor(seconds/60) + ':' + String(seconds%60).padStart(2,'0')
type Props = {
  id: 'voice' | 'dictation'
  label: string
  cancel(): void
  active?: { meter: VoiceMeter; seconds: number; limit: number; stop(): void }
}

export function RecordingBar({ id, label, cancel, active }: Props) {
  const t = useT()
  return <View style={[s.panel,id==='voice' && s.voicePanel]} testID={id+'-bar'}>
    {active && <View style={s.heading}>
      <View style={s.caption}>
        <View style={s.dot}/>
        <T tone="label" ink={color.green} style={s.label} accessibilityLiveRegion="polite">{label}</T>
      </View>
      <T tone="label" style={s.time} testID={id+'-time'} maxFontSizeMultiplier={1.5}>
        {clock(active.seconds) + ' / ' + clock(active.limit)}
      </T>
    </View>}
    <View style={s.controls}>
      <IconButton plain icon={XIcon} size={25} style={s.cancel} label={t('Otkažite snimanje')}
        onPress={cancel} testID={id+'-cancel'}/>
      {active ? <>
        <Waveform meter={active.meter} bars={id==='voice'?39:28}/>
        <Touch style={s.stop} testID={id+'-stop'} accessibilityLabel={t('Završite snimanje')} onPress={active.stop}>
          <StopIcon weight="fill" color={color.paper} size={26}/>
        </Touch>
      </> : <>
        <ActivityIndicator color={color.green}/>
        <T tone="detail" ink={color.green} accessibilityLiveRegion="polite" style={s.pending}
          testID={id+'-waiting'}>{label}</T>
      </>}
    </View>
  </View>
}

const s = StyleSheet.create({
  panel: { width:'100%', borderRadius:22, backgroundColor:color.tint, padding:9, gap:5 },
  voicePanel: { padding:6, paddingTop:7, gap:2, borderRadius:24 },
  heading: { paddingHorizontal:7, paddingTop:2, flexDirection:'row', alignItems:'center',
    justifyContent:'space-between', flexWrap:'wrap', columnGap:8 },
  caption: { flexDirection:'row', alignItems:'center', gap:7, flexShrink:1 },
  dot: { width:10, height:10, borderRadius:5, backgroundColor:color.danger },
  label: { flexShrink:1 },
  time: { fontVariant:['tabular-nums'] },
  controls: { flexDirection:'row', alignItems:'center', justifyContent:'center', gap:11 },
  wave: { flex:1, minWidth:0, maxWidth:360 },
  cancel: { width:48, height:48, borderRadius:24, backgroundColor:color.paper },
  stop: { width:52, height:52, borderRadius:26, alignItems:'center', justifyContent:'center', backgroundColor:color.green },
  pending: { flex:1, paddingRight:7 },
})
