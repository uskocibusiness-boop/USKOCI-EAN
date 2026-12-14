import { StyleSheet, type StyleProp, type TextStyle } from 'react-native';

/** Owner V17, 14 Dec 2026: rounded type throughout the app.
 * Static faces use the supplied Comfortaa outlines, renamed Uskoci Sans under
 * SIL OFL. Provenance and licence are bundled beside the native font files.
 */
export const APP_FONT_FACES = {
  400: 'UskociSans-Regular',
  500: 'UskociSans-Medium',
  600: 'UskociSans-SemiBold',
  700: 'UskociSans-Bold',
} as const;
export type AppFontFace = (typeof APP_FONT_FACES)[keyof typeof APP_FONT_FACES];

export function appFontFace(weight: TextStyle['fontWeight']): AppFontFace {
  const numeric = weight === 'bold' ? 700 : weight === 'normal' || weight === undefined ? 400 : Number(weight);
  if (!Number.isFinite(numeric) || numeric < 450) return APP_FONT_FACES[400];
  if (numeric < 550) return APP_FONT_FACES[500];
  if (numeric < 650) return APP_FONT_FACES[600];
  return APP_FONT_FACES[700];
}

/** Use a real weight, not synthetic bold. Explicit artwork fonts stay intact. */
export function withAppFont(style: StyleProp<TextStyle>): TextStyle {
  const flat = StyleSheet.flatten(style) ?? {};
  if (flat.fontFamily) return flat;
  const { fontWeight, ...rest } = flat;
  return { ...rest, fontFamily: appFontFace(fontWeight) };
}
