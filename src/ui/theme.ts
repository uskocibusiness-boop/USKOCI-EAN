import type { TextStyle, ViewStyle } from 'react-native'

export const color = {
  paper: '#FFFFFF', wash: '#FAFBFA', ink: '#17221D', green: '#006B4F', tint: '#E8F4ED',
  secondary: '#52605A', line: '#E2E8E3', strongLine: '#899790', orange: '#FF7A1A',
  warm: '#FFF4E7', amber: '#885000', danger: '#A43832', destructive: '#D71E43', blush: '#FCEEEB', veil: 'rgba(17,30,24,.32)',
}
export const font = {
  regular: 'UskociSans-Regular', medium: 'UskociSans-Medium',
  semibold: 'UskociSans-SemiBold', bold: 'UskociSans-Bold',
}

const face = (family: keyof typeof font, fontSize: number, lineHeight: number, letterSpacing = 0): TextStyle =>
  ({ color: color.ink, fontFamily: font[family], fontSize, lineHeight, letterSpacing, includeFontPadding: false })

// Uskoci Sans reaches 1.065 em above the baseline on Ć. Android shares the
// extra space above and below the text, so headings need a 1.5 em line.
const heading = (family: 'bold'|'semibold', size: number, spacing: number) =>
  face(family,size,Math.ceil(size*1.5),spacing)

export const type = {
  display: heading('bold', 30, -1.05),
  title: heading('bold', 25, -.8),
  section: heading('semibold', 21, -.55),
  card: heading('bold', 19, -.52),
  price: { ...face('bold', 19, 25, -.5), fontVariant: ['tabular-nums'] } as TextStyle,
  action: face('bold', 16, 22, -.3),
  body: face('medium', 16, 23, -.22),
  detail: face('medium', 15, 21, -.2),
  small: face('medium', 13, 18, -.1),
  label: face('bold', 13, 18, -.12),
}
export type Tone = keyof typeof type
export const card: ViewStyle = {
  backgroundColor: color.paper, borderRadius: 22, borderColor: color.line,
  borderWidth: 1, boxShadow: '0px 2px 6px rgba(22,42,33,0.065), 0px 1px 2px rgba(22,42,33,0.035)',
}
export const statusFrame = {
  green: { borderColor: '#79B59F' },
  amber: { borderColor: '#DEAC65' },
  gray: { borderColor: '#B4BFB9' },
  red: { borderColor: '#D78D87' },
} as const
export const lift: ViewStyle = {
  backgroundColor: color.paper, borderRadius: 23, borderColor: '#E9EEEA',
  borderWidth: 1, boxShadow: '0px 6px 18px rgba(27,49,40,0.06), 0px 2px 5px rgba(27,49,40,0.04)',
}
