import { useCallback, useLayoutEffect, useRef, useState, type ComponentRef } from 'react'
import type { LayoutChangeEvent, NativeScrollEvent, NativeSyntheticEvent, ScrollView } from 'react-native'

/** Equal-width horizontal photo pages. Keep the reader and its image mounted on resize. */
export function usePhotoPages(count:number,index:number,select:(page:number)=>void) {
  const list=useRef<ComponentRef<typeof ScrollView>>(null)
  const [width,measure]=useState(0)
  const pending=useRef(false)
  const drag=useRef<'active'|'interrupted'|undefined>(undefined)
  const align=useCallback(()=>{
    if (width>0) list.current?.scrollTo({x:width*index,animated:false})
  },[width,index])
  useLayoutEffect(()=>{
    pending.current=true
    if (drag.current) drag.current='interrupted'
  },[width,count])
  useLayoutEffect(align,[align])
  const onLayout=({nativeEvent:{layout}}:LayoutChangeEvent)=>{
    if (layout.width>0) measure(layout.width)
  }
  const fits=(size:number)=>Math.abs(size-width*count)<=1
  const pages={
    ref:list,
    onContentSizeChange:(size:number)=>{
      // Android can clamp the first scroll to the old track. Repeat once when
      // the new track fits. Height-only changes must not interrupt a gesture.
      if (!pending.current || !fits(size)) return
      pending.current=false
      if (drag.current!=='active') align()
    },
    onScrollBeginDrag:()=>{drag.current='active'},
    onMomentumScrollEnd:({nativeEvent:e}:NativeSyntheticEvent<NativeScrollEvent>)=>{
      const resized=drag.current==='interrupted'
      drag.current=undefined
      if (resized || Math.abs(e.layoutMeasurement.width-width)>1 ||
          (e.contentSize && !fits(e.contentSize.width)) || !Number.isFinite(e.contentOffset.x)) {
        align()
        return
      }
      select(Math.max(0,Math.min(count-1,Math.round(e.contentOffset.x/width))))
    },
  }
  return {width,onLayout,pages}
}
