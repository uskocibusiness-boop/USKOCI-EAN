import { loadAsync } from 'expo-font';
import { APP_FONT_FACES } from './appFont';

const sources: Record<(typeof APP_FONT_FACES)[keyof typeof APP_FONT_FACES], number> = {
  'UskociSans-Regular': require('../../assets/fonts/uskoci-sans/UskociSans-Regular.ttf'),
  'UskociSans-Medium': require('../../assets/fonts/uskoci-sans/UskociSans-Medium.ttf'),
  'UskociSans-SemiBold': require('../../assets/fonts/uskoci-sans/UskociSans-SemiBold.ttf'),
  'UskociSans-Bold': require('../../assets/fonts/uskoci-sans/UskociSans-Bold.ttf'),
};

let started = false;

/** The browser has no embedded fonts, so each face is registered once, under the same name the native build uses. */
export function loadAppFontWeb(): void {
  // Expo also imports Text while rendering routes on the server. Register the
  // browser faces only in the browser; native faces are embedded by expo-font.
  if (typeof document === 'undefined' || started) return;
  started = true;
  void loadAsync(sources).catch(() => {});
}
