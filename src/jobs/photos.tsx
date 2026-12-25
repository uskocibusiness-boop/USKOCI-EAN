import { useEffect, useLayoutEffect, useRef, useState, type ComponentRef, type ReactNode } from 'react'
import { Modal, ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { useIsFocused } from 'expo-router'
import { useReducedMotion } from 'react-native-reanimated'
import { useLocale } from '@/i18n'
import { MediaPhoto } from '@/media'
import { Touch } from '@/ui/controls'
import { ArrowsOutSimpleIcon } from '@/ui/icons'
import { Screen } from '@/ui/page'
import { color } from '@/ui/theme'

type Pages = {
  ids:string[]; index:number; label:(i:number)=>string
  select:(id:string)=>void; open?:(id:string)=>void
}

function PhotoPages({ids,index,label,select,open}:Pages) {
  const {t}=useLocale()
  const {height,fontScale}=useWindowDimensions()
  // Leave space for the title and fixed action on a short text-scaled screen.
  const maxHeight=Math.max(128,Math.min(290,height*.38/Math.max(1,fontScale)))
  const [width,measure]=useState(0)
  const list=useRef<ComponentRef<typeof ScrollView>>(null)
  const name=open?'job-photo':'job-photo-viewer'
  // The inline frame is inside the page margins. The modal has a separate
  // safe area. Reposition both by photo after resizing or using the picker.
  useLayoutEffect(()=>{
    if (width) list.current?.scrollTo({x:width*index,animated:false})
  },[width,index])
  function page(id:string,i:number) {
    const image=<MediaPhoto mediaId={id} label={label(i)} fit="contain" style={s.image} retryDownload={!open}/>
    return open ? <Touch quiet testID={'job-photo-'+i} onPress={()=>open(id)} style={s.fill}
      accessibilityLabel={label(i)} accessibilityHint={t('Uvećajte fotografiju')}>{image}</Touch> : image
  }
  return <View style={open?[s.inline,{maxHeight}]:s.fill} testID={name+'-viewport'}
    onLayout={e=>measure(e.nativeEvent.layout.width)}>
    {ids.length===1 ? page(ids[0],0) : width>0 && <ScrollView ref={list} style={s.fill} horizontal pagingEnabled
      directionalLockEnabled bounces={false} overScrollMode="never" showsHorizontalScrollIndicator={false}
      testID={name+'-pages'} contentContainerStyle={s.track} contentOffset={{x:width*index,y:0}}
      onMomentumScrollEnd={({nativeEvent:{contentOffset,layoutMeasurement}})=>{
        if (Math.abs(layoutMeasurement.width-width)>1 || !Number.isFinite(contentOffset.x)) return
        const next=Math.max(0,Math.min(ids.length-1,Math.round(contentOffset.x/width)))
        select(ids[next])
      }}>
      {ids.map((id,i)=><View key={id} style={{width,height:'100%'}} accessibilityElementsHidden={i!==index}
        importantForAccessibility={i===index?'auto':'no-hide-descendants'}>
        {Math.abs(i-index)<=1 && page(id,i)}
      </View>)}
    </ScrollView>}
    {open && <View pointerEvents="none" style={s.expand}><ArrowsOutSimpleIcon size={20} color={color.ink}/></View>}
  </View>
}

const frameSize=63
const frameGap=10

export function JobPhotos({ids,tiles,action}:{
  ids:string[]
  tiles?:(open:(id:string)=>void)=>ReactNode
  action?:(id:string,index:number)=>ReactNode
}) {
  const {t,language}=useLocale()
  const {width,fontScale}=useWindowDimensions()
  const reduce=useReducedMotion()
  const focused=useIsFocused()
  const [photo,select]=useState(ids[0])
  const [expanded,expand]=useState(false)
  const strip=useRef<ComponentRef<typeof ScrollView>>(null)
  const [room,size]=useState(0)
  const position=ids.indexOf(photo)
  const index=Math.max(0,position)
  const visible=focused && expanded && position>=0
  // A refreshed task may reorder or withdraw a photo while it is open.
  useEffect(()=>{
    if (position<0) select(ids[0])
    if (expanded && !visible) expand(false)
  },[position,ids,expanded,visible])
  useEffect(()=>{
    if (!visible || !room || ids.length<2) return
    const center=index*(frameSize+frameGap)+frameSize/2
    strip.current?.scrollTo({x:Math.max(0,center-room/2),animated:!reduce})
  },[index,visible,room,reduce,ids.length])

  const open=(id:string)=>{select(id);expand(true)}
  if (!ids.length) return tiles?.(open)??null
  const many=ids.length>1
  const label=(i:number)=>many?t('Fotografija {n}',{n:i+1}):t('Fotografija')
  // Leave room for the back button and both header insets at large text sizes.
  const word=language==='sr-Cyrl'||language==='mk'?158:124
  const compact=width-(action?147:97)<(word+(many?55:0))*fontScale
  const title=compact ? (index+1)+' / '+ids.length : label(index)+(many?' / '+ids.length:'')
  const close=()=>expand(false)
  const pages={ids,index,label,select}
  const picker=many && <ScrollView horizontal showsHorizontalScrollIndicator={false}
    ref={strip} style={s.rail} onLayout={e=>size(e.nativeEvent.layout.width)}
    contentContainerStyle={s.strip} keyboardShouldPersistTaps="handled">
    {ids.map((id,i)=><Touch key={id} testID={'choose-job-photo-'+i} onPress={()=>select(id)}
      accessibilityLabel={label(i)} accessibilityState={{selected:i===index}} style={[s.frame,i===index && s.selected]}>
      <MediaPhoto mediaId={id} label={label(i)} style={s.picker}/>
    </Touch>)}
  </ScrollView>
  return <>
    <View accessibilityElementsHidden={visible} importantForAccessibility={visible?'no-hide-descendants':'auto'}>
      {tiles ? tiles(open) : <PhotoPages {...pages} open={open}/>}
      {!tiles && many && <View style={s.dots} testID="job-photo-position" accessible accessibilityRole="adjustable"
        accessibilityLabel={label(index)} accessibilityValue={{min:1,max:ids.length,now:index+1}}
        accessibilityActions={[{name:'increment'},{name:'decrement'}]}
        onAccessibilityAction={({nativeEvent:{actionName}})=>{
          const next=index+(actionName==='increment'?1:actionName==='decrement'?-1:0)
          if (next!==index && ids[next]) select(ids[next])
        }}>
        {ids.map((id,i)=><View key={id} style={[s.dot,index===i && s.active]}/>)}
      </View>}
    </View>
    <Modal visible={visible} statusBarTranslucent navigationBarTranslucent
      animationType={reduce?'none':'fade'} onRequestClose={close}>
      {visible && <Screen title={title} onBack={close} end={action?.(ids[index],index)}
        scroll={false} testID="job-photo-viewer" footer={picker}>
        <PhotoPages {...pages}/>
      </Screen>}
    </Modal>
  </>
}

const s=StyleSheet.create({
  inline:{width:'100%',aspectRatio:1.5,borderRadius:18,overflow:'hidden',backgroundColor:color.wash},
  track:{height:'100%'},
  image:{width:'100%',height:'100%'},
  fill:{flex:1},
  expand:{position:'absolute',right:11,top:11,width:46,height:46,alignItems:'center',justifyContent:'center',
    backgroundColor:color.paper,borderRadius:24,boxShadow:'0px 1px 5px rgba(24,48,30,.13)'},
  dots:{flexDirection:'row',justifyContent:'center',alignItems:'center',gap:5,paddingTop:9,paddingBottom:2},
  dot:{width:6,height:6,borderRadius:3,backgroundColor:color.secondary,opacity:0.33},
  active:{width:16,opacity:1,backgroundColor:color.green},
  rail:{flexGrow:0},
  strip:{gap:frameGap,paddingVertical:2},
  picker:{width:53,height:53,borderRadius:10,backgroundColor:color.wash},
  frame:{width:frameSize,height:frameSize,overflow:'hidden',padding:3,borderWidth:2,borderColor:'transparent',borderRadius:15},
  selected:{borderColor:color.green},
})
