import { useEffect, useState } from 'react'

// Reveal newly appended words in small batches. Recognition can revise
// earlier words, so replace a corrected prefix immediately. The actual
// transcript and the receipt never wait for this display-only effect.
export function useRevealedText(value:string,instant:boolean) {
  const [shown,set]=useState('')
  const replacing=!value.startsWith(shown)
  const immediate=instant || replacing || !value
  const first=immediate ? value : shown || value.match(/^\s*\S+\s*/u)?.[0] || value
  useEffect(()=>{
    if (immediate || first===value) {
      if (shown!==value) set(value)
      return
    }
    const words=value.slice(first.length).match(/\S+\s*|\s+/gu) ?? []
    const step=Math.max(1,Math.ceil(words.length/5))
    let size=first.length, index=0
    const timer=setInterval(()=>{
      for (let n=0;n<step && index<words.length;n++) size+=words[index++]!.length
      set(value.slice(0,size))
      if (index>=words.length) clearInterval(timer)
    },32)
    return ()=>clearInterval(timer)
  },[value,instant])
  return first
}
