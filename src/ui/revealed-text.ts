import { useEffect, useRef, useState } from 'react'

// Show the first word immediately. More chunks arriving inside the same
// frame must not reset the clock. A different transcription, cancellation
// or reduced-motion setting replaces the display without a queued replay.
export function useRevealedText(value:string,instant:boolean) {
  const [shown,set]=useState('')
  const target=useRef(value)
  const first=(instant || !value.startsWith(shown) || !value)
    ? value : shown || value.match(/^\s*\S+/u)?.[0] || value
  const growing=first!==value
  useEffect(()=>{target.current=value},[value])
  useEffect(()=>{
    if (!growing) {
      set(first)
      return
    }
    const timer=setTimeout(()=>{
      const current=target.current
      if (!current.startsWith(first)) return
      const words=current.slice(first.length).match(/\s*\S+|\s+$/gu) ?? []
      set(first+words.slice(0,Math.ceil(words.length/4)).join(''))
    },32)
    return ()=>clearTimeout(timer)
  },[first,growing])
  return first
}
