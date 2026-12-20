import { memo } from 'react'
import { View } from 'react-native'
import Svg, { G, Path, Rect } from 'react-native-svg'
import { color } from './theme'

type NavProps={name:string;selected:boolean}

function Destination({name,selected}:NavProps) {
  const ink=selected?color.green:color.secondary
  const face=selected?color.green:color.paper
  const detail=selected?color.paper:ink
  switch (name) {
    case 'index':
      return <G stroke={ink} strokeWidth={1.9} strokeLinejoin="round" strokeLinecap="round">
        <Path fill={face} d="M4.7 11 12.1 4.3a2.9 2.9 0 0 1 3.8 0l7.4 6.7v10.1a3 3 0 0 1-3 3H7.7a3 3 0 0 1-3-3Z"/>
        <Path fill="none" d="M2.2 13.25 4.7 11m18.6 0 2.5 2.25"/>
        <Path fill={color.paper} stroke={detail} d="M10.8 23.8v-6.9a1.9 1.9 0 0 1 1.9-1.9h2.6a1.9 1.9 0 0 1 1.9 1.9v6.9"/>
      </G>
    case 'zadaci':
      return <G stroke={ink} strokeWidth={1.85} strokeLinejoin="round" strokeLinecap="round">
        <Rect x={4.65} y={4.25} width={18.7} height={20.6} rx={3.5} fill={face}/>
        <Rect x={9.25} y={2.5} width={9.5} height={4.1} rx={2.05} fill={color.paper}/>
        <Path stroke={detail} fill="none" d="m8.3 12.6 1.55 1.55 2.95-3.1m3.1 1.7h3.8M8.3 18.8l1.55 1.55 2.95-3.1m3.1 1.7h3.8"/>
      </G>
    case 'dogovori':
      return <G stroke={ink} strokeWidth={1.8} strokeLinecap="round" strokeLinejoin="round">
        <Path fill={face} d="m5.9 7.4 4.3-1.8c1.4-.54 2.72-.27 3.8.44a5 5 0 0 1 4-.45l4.1 1.8 1.3 8.1-2.2 2.1a2.07 2.07 0 0 1-2.65 2.3 2.15 2.15 0 0 1-3.05 1.75c-.89 1.61-2.68 1.68-3.97.48l-7-6.5Z"/>
        <Path fill="none" stroke={detail} d="m14 6.8-4.16 3.74c-1.9 1.74.6 4.08 2.48 2.64L15 11.1l5.42 5.35m-4.35.1 2.12 2.06m-5 .61 1.89 1.8"/>
        <Path fill={color.paper} d="m3.15 5.35 4.2 1.05-2.3 10.1-3.6-.95ZM24.85 5.35l-4.2 1.05 2.3 10.1 3.6-.95Z"/>
      </G>
    case 'poruke':
      return <G stroke={ink} strokeWidth={1.9} strokeLinejoin="round" strokeLinecap="round">
        <Path fill={face} d="M9.2 4h9.6a6.1 6.1 0 0 1 6.1 6.1v5.6a6.1 6.1 0 0 1-6.1 6.1h-8.5l-5.55 3 .42-4.6A6.29 6.29 0 0 1 3.1 15.7v-5.6A6.1 6.1 0 0 1 9.2 4Z"/>
        <Path stroke={detail} fill="none" d="M8.8 10.8h10.4M8.8 15.4h7.1"/>
      </G>
    default:return null
  }
}

// Fill, label and underline all follow the focused key in the same render.
// The press feedback belongs to the touch target, not a second icon clock.
export const NavIcon=memo(function NavIcon({name,selected}:NavProps) {
  return <View accessible={false} importantForAccessibility="no-hide-descendants">
    <Svg width={27} height={27} viewBox="0 0 28 28" accessible={false}>
      <Destination name={name} selected={selected}/>
    </Svg>
  </View>
})
