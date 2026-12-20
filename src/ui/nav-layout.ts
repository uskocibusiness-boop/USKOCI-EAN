// Maximum advances in em across medium and bold Uskoci Sans. Using both
// weights keeps every tab in place when a different route becomes active.
const latin={index:4.28,zadaci:3.70,dogovori:4.82,poruke:3.66}
const cyrillic={index:5.04,zadaci:4.08,dogovori:5.41,poruke:3.97}
export const tabLabelSize=13

export function navLayout(width:number,fontScale:number,isCyrillic:boolean) {
  const margin=width<330?6:width<360?8:11
  const inner=Math.max(1,width-2*margin-4)
  const advances=isCyrillic?cyrillic:latin
  const total=advances.index+advances.zadaci+advances.dogovori+advances.poruke
  const maxScale=Math.max(1,Math.min(1.5,(inner-20)/(total*tabLabelSize)))
  const point=tabLabelSize*Math.min(fontScale,maxScale)
  const room=inner/4
  const spare=(inner-total*point)/4
  const equal=advances.dogovori*point+5<=room
  const cells:Record<string,number>={}
  for (const [key,advance] of Object.entries(advances)) {
    cells[key]=equal?room:advance*point+spare
  }
  return {margin,maxScale,cells}
}
