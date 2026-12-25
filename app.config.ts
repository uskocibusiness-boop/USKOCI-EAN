import type { ExpoConfig } from 'expo/config';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

const target = process.env.USKOCI_TARGET ?? 'local';
if (!['local', 'staging', 'play', 'appstore'].includes(target)) throw new Error('Unknown USKOCI_TARGET');
const local = target === 'local';
const play = target === 'play';
const appStore = target === 'appstore';
const production = play || appStore;
const identifier = production ? 'rs.uskoci' : local ? 'rs.uskoci.integral' : 'rs.uskoci.staging';
const locales = require('./scripts/ios-locales.json') as typeof import('./scripts/ios-locales.json');
const base = locales['sr-Latn'].ios;
const localUrl = 'http://127.0.0.1:57521';
const localFile = local && process.env.USKOCI_LOCAL_CLIENT;
const dev = localFile ? JSON.parse(readFileSync(localFile, 'utf8')) : null;
const url = local ? localUrl : process.env.USKOCI_API_URL;
const publishableKey = local ? dev?.publishableKey ?? '' : process.env.USKOCI_PUBLISHABLE_KEY;
const projectId = local ? undefined : process.env.USKOCI_EAS_PROJECT_ID?.toLowerCase();
const iosPush = !play && !!projectId;
const googleServicesFile = local || appStore ? undefined : process.env.USKOCI_GOOGLE_SERVICES || undefined;
const androidPush = !!projectId && !!googleServicesFile;
// Only local and staging builds may use the development defaults.
const iosBuild = process.env.USKOCI_IOS_BUILD_NUMBER ?? (appStore ? '' : '1');
const androidNumber = process.env.USKOCI_VERSION_CODE ?? (play ? '' : '45');
const versionCode = Number(androidNumber);
const appVersion = process.env.USKOCI_APP_VERSION ?? (production ? '' : '1.0.0');
const sourceSha = process.env.USKOCI_SOURCE_SHA;
if (sourceSha !== undefined && !/^(?:[0-9a-f]{7,12}|[0-9a-f]{40})$/i.test(sourceSha)) {
  throw new Error('USKOCI_SOURCE_SHA must be a 7–12 or 40 character Git revision');
}
const sourceRevision = sourceSha?.slice(0,12).toLowerCase();
function signInFlag(name: 'USKOCI_GOOGLE_SIGNIN' | 'USKOCI_APPLE_SIGNIN') {
  const value = process.env[name];
  if (value !== undefined && value !== '0' && value !== '1') throw new Error(`Set ${name} to 0 or 1`);
  return value === '1';
}
const signIn = { google: signInFlag('USKOCI_GOOGLE_SIGNIN'), apple: signInFlag('USKOCI_APPLE_SIGNIN') };

if (dev && dev.url?.replace(/\/$/, '') !== localUrl) throw new Error('Unexpected local server');
if ((!local || dev) && (!url || (!local && !/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(url))
    || !/^sb_publishable_[\w-]+$/.test(publishableKey ?? ''))) {
  throw new Error('Provide a publishable client key and the matching endpoint');
}
if (!appStore && (!/^[1-9]\d{0,9}$/.test(androidNumber) || versionCode > 2100000000)) throw new Error('Invalid version code (USKOCI_VERSION_CODE)');
if (!/^(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)$/.test(appVersion)) {
  throw new Error('USKOCI_APP_VERSION must be a release label like 1.0.1');
}
if (!play && !/^[1-9]\d{0,3}(?:\.\d{1,2}){0,2}$/.test(iosBuild)) throw new Error('Invalid iOS build number (USKOCI_IOS_BUILD_NUMBER)');
if ((production || projectId) && !/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/.test(projectId ?? '')) {
  throw new Error('Provide a valid EAS project ID for push notifications');
}
if (play && !googleServicesFile) throw new Error('A Play build requires Firebase configuration');

// Follow Expo's project-relative path semantics, including absolute EAS file
// variables. A single Firebase download may contain several Android apps.
if (googleServicesFile) {
  type Client = { client_info?: { android_client_info?: { package_name?: string } } };
  let file: { type?: string; private_key?: unknown; client?: Client[] } | null;
  try {
    file = JSON.parse(readFileSync(resolve(__dirname, googleServicesFile), 'utf8').replace(/^\uFEFF/, ''));
  } catch {
    // Never propagate a path, OS error or JSON fragment to build logs.
    throw new Error(`USKOCI_GOOGLE_SERVICES must point to a readable Firebase client JSON for ${identifier}`);
  }
  if (!file || file.type === 'service_account' || file.private_key != null || !Array.isArray(file.client) ||
      !file.client.some(client => client?.client_info?.android_client_info?.package_name === identifier)) {
    throw new Error(`USKOCI_GOOGLE_SERVICES requires an Android client for ${identifier}`);
  }
}

const config: ExpoConfig = {
  name: production ? 'USKOČI' : local ? 'USKOČI · Lokalno' : 'USKOČI · Test',
  slug: 'uskoci',
  scheme: production ? 'uskociapp' : local ? 'uskoci-integral' : 'uskoci-staging',
  version: appVersion,
  platforms: play ? ['android'] : appStore ? ['ios'] : ['android', 'ios'],
  locales: play ? undefined : locales,
  icon: './assets/brand/icon.png',
  orientation: appStore ? 'portrait' : 'default',
  userInterfaceStyle: 'light',
  updates: { enabled: false },
  ios: play ? undefined : {
    bundleIdentifier: identifier,
    buildNumber: iosBuild,
    deploymentTarget: '16.4',
    supportsTablet: false,
    icon: './assets/brand/icon.png',
    infoPlist: {
      ...base,
      CFBundleAllowMixedLocalizations: true,
      NSAppTransportSecurity: { NSAllowsArbitraryLoads: false, ...(local && { NSAllowsLocalNetworking: true }) },
    },
  },
  android: appStore ? undefined : {
    package: identifier,
    versionCode,
    allowBackup: false,
    adaptiveIcon: {
      backgroundColor: '#ffffff',
      backgroundImage: './assets/brand/adaptive-background.png',
      foregroundImage: './assets/brand/adaptive-foreground.png',
    },
    ...(googleServicesFile ? { googleServicesFile } : {}),
    blockedPermissions: [
      'android.permission.READ_EXTERNAL_STORAGE', 'android.permission.WRITE_EXTERNAL_STORAGE',
      'android.permission.READ_MEDIA_IMAGES', 'android.permission.READ_MEDIA_VIDEO',
      'android.permission.READ_MEDIA_AUDIO', 'android.permission.ACCESS_BACKGROUND_LOCATION',
      'android.permission.CAMERA', 'android.permission.READ_MEDIA_VISUAL_USER_SELECTED',
      'android.permission.USE_BIOMETRIC', 'android.permission.USE_FINGERPRINT',
      'android.permission.SYSTEM_ALERT_WINDOW', 'android.permission.REQUEST_INSTALL_PACKAGES',
      'com.google.android.gms.permission.AD_ID',
    ],
  },
  plugins: [
    ['./scripts/ios-policy.cjs', { target, iosPush }],
    'expo-router',
    ['expo-splash-screen', { backgroundColor: '#ffffff', image: './assets/brand/splash.png',
      imageWidth: 144, resizeMode: 'contain' }],
    ['expo-font', { fonts: [
      ...['Regular', 'Medium', 'SemiBold', 'Bold'].map(weight => './assets/fonts/UskociSans-' + weight + '.ttf'),
      ...(signIn.google ? ['./assets/fonts/GoogleSans-Medium.ttf'] : []),
    ] }],
    ['expo-localization', { supportedLocales: { ios: Object.keys(locales) } }],
    ['expo-secure-store', { configureAndroidBackup: false, faceIDPermission: false }],
    ['expo-notifications', {
      defaultChannel: 'activity', color: '#006B4F', mode: appStore ? 'production' : 'development',
      enableRemoteNotifications: iosPush, enableBackgroundRemoteNotifications: false,
    }],
    ['expo-image-picker', {
      cameraPermission: false, photosPermission: base.NSPhotoLibraryUsageDescription,
      // Setting this to false would remove RECORD_AUDIO from the entire Android app.
      microphonePermission: base.NSMicrophoneUsageDescription,
    }],
    ['expo-audio', {
      microphonePermission: base.NSMicrophoneUsageDescription,
      recordAudioAndroid: true, enableBackgroundPlayback: false, enableBackgroundRecording: false,
    }],
    ['expo-location', {
      locationWhenInUsePermission: base.NSLocationWhenInUseUsageDescription,
      locationAlwaysPermission: false, locationAlwaysAndWhenInUsePermission: false,
      locationFullAccuracyPermission: false, isIosReducedAccuracyByDefault: true, motionUsagePermission: false,
      isIosBackgroundLocationEnabled: false,
      isAndroidBackgroundLocationEnabled: false, isAndroidForegroundServiceEnabled: false,
    }],
    '@maplibre/maplibre-react-native',
    ['./scripts/android-policy.cjs', { local, play }],
  ],
  extra: { target, url, publishableKey, androidPush, ...(sourceRevision ? { sourceRevision } : {}),
    signIn, ...(projectId ? { eas: { projectId } } : {}) },
};
export default config;
