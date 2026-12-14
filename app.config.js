'use strict';
const { buildIdentity } = require('./scripts/build-identity.cjs');
const { assertProductionTarget, assertCandidateContractsDisabled, assertLabBuildContract, LAB_PROFILE, LAB_RUNTIME, LAB_URL } = require('./scripts/build-contract.cjs');
const { SOUND_ASSETS } = require('./scripts/notification-audio-assets.cjs');

// Expo supplies normalized app.json, including each disposable workflow's
// package/label overrides. Never replace those with the preview identity.
// The Google Play identity (owner, 2026-09-23: "rs.uskoci"). Only the EAS production profile, the store app bundle,
// takes it; the preview APK and every CI build keep the package they are given. A package is permanent in Play Console.
const STORE_PACKAGE = 'rs.uskoci';
const IOS_PREVIEW_BUNDLE = 'rs.uskoci.preview';
const STORE_FIREBASE_FILE = './config/firebase/google-services.production.json';
const PREVIEW_RUNTIME = 'uskoci-v2-preview-r1';
const PRODUCTION_RUNTIME = 'uskoci-v1-production-r1';
const UPDATE_URL = 'https://u.expo.dev/1e6cc490-9851-4741-9226-128612122db6';
const NEARBY_PERMISSION = 'USKOČI koristi jednu lokaciju kada izaberete „U blizini”, kako bi prikazao mapu zadataka u Vašoj okolini.';
const MICROPHONE_PERMISSION = 'USKOČI koristi mikrofon samo kada pokrenete glasovni unos ili snimanje glasovne poruke.';

module.exports = ({ config }) => {
  assertProductionTarget(process.env);
  assertCandidateContractsDisabled(process.env);
  const profile = process.env.EAS_BUILD_PROFILE;
  const otaTarget = process.env.USKOCI_OTA_TARGET;
  if (profile && otaTarget && ((profile === 'production') !== (otaTarget === 'production'))) {
    throw new Error('USKOCI_OTA_TARGET_PROFILE_MISMATCH');
  }
  const production = profile === 'production' || otaTarget === 'production';
  const labPreview = profile === LAB_PROFILE || otaTarget === LAB_PROFILE || process.env.USKOCI_LAB_PHONE_PREVIEW_BUILD === '1';
  if (labPreview) assertLabBuildContract(process.env);
  if (!labPreview && process.env.EXPO_PUBLIC_SUPABASE_URL === LAB_URL) throw new Error('USKOCI_LAB_PROFILE_REQUIRED');
  const channel = production ? 'production' : labPreview ? LAB_PROFILE : 'preview';
  const runtimeVersion = production ? PRODUCTION_RUNTIME : labPreview ? LAB_RUNTIME : PREVIEW_RUNTIME;
  const android = { ...config.android };
  // Expo's template includes overlay access, but USKOČI has no draw-over-other-apps feature.
  android.blockedPermissions = [...new Set([...(android.blockedPermissions ?? []), 'android.permission.SYSTEM_ALERT_WINDOW'])];
  if (production) android.package = STORE_PACKAGE;
  android.permissions = [...new Set([...(android.permissions ?? []),
    'android.permission.ACCESS_FINE_LOCATION', 'android.permission.ACCESS_COARSE_LOCATION'])];
  const ios = { ...config.ios,
    bundleIdentifier: production ? STORE_PACKAGE : config.ios?.bundleIdentifier ?? IOS_PREVIEW_BUNDLE,
    infoPlist: { ...config.ios?.infoPlist,
    NSLocationWhenInUseUsageDescription: NEARBY_PERMISSION,
  } };
  const inertPlugin = './plugins/withFirebaseEnrollmentDisabled.js';
  const pushProof = process.env.USKOCI_PUSH_PROOF_BUILD === '1';
  const phonePreview = process.env.USKOCI_PHONE_PREVIEW_BUILD === '1';
  if (phonePreview && (production || profile !== (labPreview ? LAB_PROFILE : 'preview') || !pushProof
    || android.package !== 'rs.uskoci.preview'
    || process.env.EXPO_PUBLIC_SUPABASE_URL !== (labPreview ? LAB_URL : 'https://leqcwgzvjsxugfgzdmth.supabase.co'))) {
    throw new Error('PHONE_PREVIEW_REQUIRES_CANONICAL_PREVIEW_PUSH_PROOF_BUILD');
  }
  const devAutoPush = process.env.EXPO_PUBLIC_USKOCI_DEV_AUTO_PUSH_ENROLL === '1';
  const plugins = (config.plugins ?? []).filter(plugin =>
    (Array.isArray(plugin) ? plugin[0] : plugin) !== inertPlugin);
  if (!production) {
    // Native sounds require a new binary/runtime. This only embeds original
    // resources; it does not reroute old tokens or reset the default channel.
    const index = plugins.findIndex(plugin => (Array.isArray(plugin) ? plugin[0] : plugin) === 'expo-notifications');
    const previous = index < 0 ? {} : Array.isArray(plugins[index]) ? plugins[index][1] ?? {} : {};
    const notificationPlugin = ['expo-notifications', { ...previous,
      sounds: [...new Set([...(previous.sounds ?? []), ...SOUND_ASSETS])] }];
    if (index < 0) plugins.push(notificationPlugin); else plugins[index] = notificationPlugin;
  }
  const mapPlugin = '@maplibre/maplibre-react-native';
  const photoPlugin = 'expo-image-picker';
  const locationPlugin = 'expo-location';
  if (!plugins.some(plugin => (Array.isArray(plugin) ? plugin[0] : plugin) === locationPlugin)) {
    // A single foreground observation on explicit Nearby. No background tracking, service or motion permission.
    plugins.push([locationPlugin, {
      locationWhenInUsePermission: NEARBY_PERMISSION,
      locationAlwaysPermission: false,
      locationAlwaysAndWhenInUsePermission: false,
      motionUsagePermission: false,
      isIosBackgroundLocationEnabled: false,
      isAndroidBackgroundLocationEnabled: false,
      isAndroidForegroundServiceEnabled: false,
      isAndroidMotionActivityEnabled: false,
    }]);
  }
  if (!plugins.some(plugin => (Array.isArray(plugin) ? plugin[0] : plugin) === photoPlugin)) {
    plugins.push([photoPlugin, {
      photosPermission: 'Izaberite fotografiju za zadatak, profil ili razgovor.',
      cameraPermission: 'USKOČI koristi kameru kada izaberete da fotografišete zadatak, profil ili sadržaj razgovora.',
      microphonePermission: MICROPHONE_PERMISSION,
    }]);
  }
  if (!plugins.some(plugin => (Array.isArray(plugin) ? plugin[0] : plugin) === mapPlugin)) {
    plugins.push(mapPlugin);
  }
  // A02/A03 (owner, 2026-10-02): foreground-only voice. Both background services are explicitly disabled.
  const audioPlugin = 'expo-audio';
  if (!plugins.some(plugin => (Array.isArray(plugin) ? plugin[0] : plugin) === audioPlugin)) {
    plugins.push([audioPlugin, {
      microphonePermission: MICROPHONE_PERMISSION,
      recordAudioAndroid: true,
      enableBackgroundRecording: false,
      enableBackgroundPlayback: false,
    }]);
  }
  if (devAutoPush && (!pushProof || production || android.package !== 'rs.uskoci.preview'
    || process.env.EXPO_PUBLIC_SUPABASE_URL !== (labPreview ? LAB_URL : 'https://leqcwgzvjsxugfgzdmth.supabase.co'))) {
    throw new Error('DEV_AUTO_PUSH_REQUIRES_ISOLATED_PREVIEW_PUSH_PROOF_BUILD');
  }
  if (pushProof && android.package !== 'rs.uskoci.preview') {
    throw new Error('USKOCI_PUSH_PROOF_BUILD_REQUIRES_PREVIEW_PACKAGE');
  }
  if (android.package === 'rs.uskoci.preview') {
    android.googleServicesFile = './config/firebase/google-services.json';
    // Ordinary preview builds stay consent-safe and provider-inert. The dedicated
    // push proof is the only build that may initialise Firebase Messaging.
    if (!pushProof) plugins.push(inertPlugin);
  } else if (production && android.package === STORE_PACKAGE) {
    android.googleServicesFile = STORE_FIREBASE_FILE;
  } else {
    // Preview Firebase has no Android client for proof/dev/unknown packages.
    delete android.googleServicesFile;
  }
  // The side-by-side QA APK must keep the exact bundle being attested, even online.
  // Ordinary preview builds retain their existing OTA channel and behaviour.
  const embeddedOnly = android.package === 'rs.uskoci.preview.qa' || phonePreview;
  const updates = { ...config.updates, url: UPDATE_URL, enabled: !embeddedOnly,
    checkAutomatically: embeddedOnly ? 'NEVER' : 'ON_LOAD', fallbackToCacheTimeout: 0,
    requestHeaders: { ...(config.updates?.requestHeaders ?? {}), 'expo-channel-name': channel } };
  if (embeddedOnly) updates.useEmbeddedUpdate = true;
  return { ...config, ...(labPreview ? { name: 'USKOČI • LAB' } : {}), android, ios, plugins, runtimeVersion, updates, extra: { ...config.extra,
    uskociBuild: { ...buildIdentity({ root: __dirname, version: config.version }), runtimeVersion, updateChannel: channel,
      groupMedia: process.env.EXPO_PUBLIC_GROUP_MEDIA === '1' },
  } };
};

module.exports.otaConfig = { PREVIEW_RUNTIME, LAB_RUNTIME, PRODUCTION_RUNTIME, UPDATE_URL };
// Public release identity only; inspection must not need to bypass the build guard.
module.exports.androidReleaseIdentity = Object.freeze({ package: STORE_PACKAGE, runtimeVersion: PRODUCTION_RUNTIME,
  googleServicesFile: STORE_FIREBASE_FILE });
// A bundle identity is preparation only; no App ID, signing, APNs or Apple login is activated here.
module.exports.iosReleaseIdentity = Object.freeze({ bundleIdentifier: STORE_PACKAGE,
  previewBundleIdentifier: IOS_PREVIEW_BUNDLE, runtimeVersion: PRODUCTION_RUNTIME });
