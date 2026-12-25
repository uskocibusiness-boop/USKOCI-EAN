import type { Language } from '../region/index.ts'

// Maximum advances in em across medium and bold Uskoci Sans. Using both
// weights keeps every tab in place when a different route becomes active.
const latin={index:4.28,zadaci:3.70,dogovori:4.82,poruke:3.66}
const labels:Record<Language,typeof latin>={
  'sr-Latn':latin,bs:latin,hr:latin,
  'sr-Cyrl':{index:5.04,zadaci:4.08,dogovori:5.41,poruke:3.97},
  mk:{index:5.04,zadaci:3.97,dogovori:5.41,poruke:4.16},
  sl:{index:3.63,zadaci:3.78,dogovori:4.82,poruke:5.11},
  sq:{index:2.46,zadaci:3.91,dogovori:6.96,poruke:5.07},
  en:{index:3.11,zadaci:3.00,dogovori:6.30,poruke:5.21},
}
export const tabLabelSize=13

export function navLayout(width:number,fontScale:number,language:Language) {
  const compact=width<265
  const margin=width<244?1:compact?3:width<330?6:width<360?8:11
  const inner=Math.max(1,width-2*margin-4)
  const advances=labels[language]
  const longest=Object.values(advances).sort((a,b)=>b-a)
  const room=inner/4
  const target=Math.min(room,48)
  const gap=width<280?2:5
  // Leave a full tap target for each short word (e.g. Kreu) while
  // fitting the longest one, two, three and finally all four labels.
  let sum=0
  const limit=Math.min(...longest.map((em,i)=>{
    sum+=em
    return (inner-target*(3-i)-gap*(i+1))/sum
  }))
  const base=compact && (language==='sr-Cyrl' || language==='mk') ? 12 : tabLabelSize
  const labelSize=Math.max(11,Math.min(base,Math.floor(limit)))
  const maxScale=Math.max(1,Math.min(1.5,limit/labelSize))
  const point=labelSize*Math.min(fontScale,maxScale)
  const need=(em:number)=>Math.max(target,em*point+gap)
  const spare=Math.max(0,inner-longest.reduce((used,em)=>used+need(em),0))/4
  const equal=need(longest[0]!)<=room
  const cells:Record<string,number>={}
  for (const [key,advance] of Object.entries(advances)) {
    cells[key]=equal?room:need(advance)+spare
  }
  return {margin,maxScale,cells,labelSize,compact}
}
