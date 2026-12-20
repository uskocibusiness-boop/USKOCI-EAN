import type { ExpoConfig } from 'expo/config';
import { readFileSync } from 'node:fs';

const target = process.env.USKOCI_TARGET ?? 'local';
if (!['local', 'staging', 'play'].includes(target)) throw new Error('Unknown USKOCI_TARGET');
const local = target === 'local';
const play = target === 'play';
const localUrl = 'http://127.0.0.1:57521';
const localFile = local && process.env.USKOCI_LOCAL_CLIENT;
const dev = localFile ? JSON.parse(readFileSync(localFile, 'utf8')) : null;
const url = local ? localUrl : process.env.USKOCI_API_URL;
const publishableKey = local ? dev?.publishableKey ?? '' : process.env.USKOCI_PUBLISHABLE_KEY;
const projectId = !local && process.env.USKOCI_EAS_PROJECT_ID;
const versionCode = Number(process.env.USKOCI_VERSION_CODE ?? 37);

if (dev && dev.url?.replace(/\/$/, '') !== localUrl) throw new Error('Unexpected local server');
if ((!local || dev) && (!url || (!local && !/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(url))
    || !/^sb_publishable_[\w-]+$/.test(publishableKey ?? ''))) {
  throw new Error('Provide a publishable client key and the matching endpoint');
}
if (!Number.isSafeInteger(versionCode) || versionCode < 1) throw new Error('Invalid version code');
if (play && (!projectId || !process.env.USKOCI_GOOGLE_SERVICES)) {
  throw new Error('A Play build requires an EAS project and Firebase configuration');
}

const config: ExpoConfig = {
  name: play ? 'USKOČI' : local ? 'USKOČI · Lokalno' : 'USKOČI · Test',
  slug: 'uskoci',
  scheme: play ? 'uskociapp' : local ? 'uskoci-integral' : 'uskoci-staging',
  version: '1.0.0',
  platforms: ['android'],
  icon: './assets/brand/icon.png',
  orientation: 'portrait',
  userInterfaceStyle: 'light',
  updates: { enabled: false },
  android: {
    package: play ? 'rs.uskoci' : local ? 'rs.uskoci.integral' : 'rs.uskoci.staging',
    versionCode,
    allowBackup: false,
    adaptiveIcon: {
      backgroundColor: '#ffffff',
      backgroundImage: './assets/brand/adaptive-background.png',
      foregroundImage: './assets/brand/adaptive-foreground.png',
    },
    ...(local ? {} : { googleServicesFile: process.env.USKOCI_GOOGLE_SERVICES }),
    blockedPermissions: [
      'android.permission.READ_EXTERNAL_STORAGE', 'android.permission.WRITE_EXTERNAL_STORAGE',
      'android.permission.READ_MEDIA_IMAGES', 'android.permission.READ_MEDIA_VIDEO',
      'android.permission.READ_MEDIA_AUDIO', 'android.permission.ACCESS_BACKGROUND_LOCATION',
      'android.permission.SYSTEM_ALERT_WINDOW', 'android.permission.REQUEST_INSTALL_PACKAGES',
      'com.google.android.gms.permission.AD_ID',
    ],
  },
  plugins: [
    'expo-router',
    ['expo-splash-screen', { backgroundColor: '#ffffff', image: './assets/brand/splash.png',
      imageWidth: 144, resizeMode: 'contain' }],
    ['expo-font', { fonts: ['Regular', 'Medium', 'SemiBold', 'Bold'].map(weight =>
      './assets/fonts/UskociSans-' + weight + '.ttf') }],
    'expo-localization',
    ['expo-secure-store', { configureAndroidBackup: false }],
    ['expo-notifications', { defaultChannel: 'activity', color: '#006B4F' }],
    ['expo-image-picker', { cameraPermission: false }],
    ['expo-audio', { recordAudioAndroid: true, enableBackgroundPlayback: false, enableBackgroundRecording: false }],
    ['expo-location', { isAndroidBackgroundLocationEnabled: false, isAndroidForegroundServiceEnabled: false }],
    '@maplibre/maplibre-react-native',
    ['./scripts/android-policy.cjs', { local, play }],
  ],
  extra: { target, url, publishableKey, ...(projectId ? { eas: { projectId } } : {}) },
};
export default config;
