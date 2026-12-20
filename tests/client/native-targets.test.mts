import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import ts from 'typescript'
import type { ExpoConfig } from 'expo/config'
import { confirmationCode, confirmationTarget, type Channel } from '../../src/auth/confirmation.ts'

const root = new URL('../../',import.meta.url)
const code = ts.transpileModule(readFileSync(new URL('app.config.ts',root),'utf8'),{
  compilerOptions:{ target:ts.ScriptTarget.ES2022, module:ts.ModuleKind.CommonJS },
}).outputText
const locales = JSON.parse(readFileSync(new URL('scripts/ios-locales.json',root),'utf8'))
const example = {
  USKOCI_API_URL:'https://fixture.supabase.co',
  USKOCI_PUBLISHABLE_KEY:'sb_publishable_' + 'synthetic_fixture',
  USKOCI_EAS_PROJECT_ID:'22222222-2222-4222-8222-222222222222',
}
const play = { ...example, USKOCI_GOOGLE_SERVICES:'fixture.json' }

// No reference to process.env, real native folders, the filesystem client or a real service.
function config(target: string, vars: Record<string,string> = {}): ExpoConfig {
  const exports: { default?: ExpoConfig } = {}
  runInNewContext(code,{ exports, process:{ env:{ ...vars, USKOCI_TARGET:target } },
    require(name: string) {
      if (name === './scripts/ios-locales.json') return locales
      if (name === 'node:fs') return { readFileSync: () => assert.fail('Unexpected client file') }
      throw Error('Unexpected dependency')
    },
  },{ timeout:2000 })
  return JSON.parse(JSON.stringify(exports.default))
}

function plugin(app: ExpoConfig, name: string) {
  const value = app.plugins?.find(row => Array.isArray(row) && row[0] === name)
  assert.ok(Array.isArray(value) && value[1])
  return value[1] as Record<string,unknown>
}

test('app stores use separate native targets and production redirects, never trial redirects', () => {
  const app = config('appstore',{ ...example, USKOCI_IOS_BUILD_NUMBER:'12.2' })
  assert.equal(app.extra?.target,'appstore')
  assert.deepEqual(app.platforms,['ios'])
  assert.equal(app.android,undefined)
  assert.equal(app.ios?.bundleIdentifier,'rs.uskoci')
  assert.equal(app.ios?.buildNumber,'12.2')
  assert.equal(app.ios?.deploymentTarget,'16.4')
  assert.equal(app.ios?.supportsTablet,false)
  assert.equal(plugin(app,'expo-notifications').mode,'production')
  const android = config('play',play)
  assert.deepEqual(android.platforms,['android'])
  assert.equal(android.ios,undefined)
  assert.equal(android.android?.package,'rs.uskoci')
  assert.equal(android.android?.allowBackup,false)
  assert.equal(android.extra?.androidPush,true)
  assert.equal(app.extra?.androidPush,false)
  for (const target of ['local','staging','appstore','play'] as const) {
    const prefix = confirmationTarget(target)
    const code = '11111111-2222-4333-8444-555555555555'
    const raw = prefix+'?code='+code
    assert.equal(prefix,config(target,play).scheme+'://auth')
    assert.equal(confirmationCode(raw,target),code)
    assert.equal(confirmationCode(raw+'#access_token=x',target),undefined)
    for (const other of ['local','staging','appstore','play'] as Channel[]) {
      if (confirmationTarget(other)!==prefix) assert.equal(confirmationCode(raw,other),undefined)
    }
  }
  assert.equal(confirmationTarget('appstore'),'uskociapp://auth')
})

test('only local builds accept local networking, remote notifications need platform setup', () => {
  const dev = config('local',play)
  const trial = config('staging',example)
  assert.equal(dev.ios?.bundleIdentifier,'rs.uskoci.integral')
  assert.equal(trial.ios?.bundleIdentifier,'rs.uskoci.staging')
  assert.deepEqual(dev.ios?.infoPlist?.NSAppTransportSecurity,
    { NSAllowsArbitraryLoads:false, NSAllowsLocalNetworking:true })
  assert.deepEqual(trial.ios?.infoPlist?.NSAppTransportSecurity,{ NSAllowsArbitraryLoads:false })
  assert.equal(dev.extra?.eas,undefined)
  assert.equal(dev.extra?.androidPush,false)
  assert.equal(trial.extra?.androidPush,false)
  assert.equal(config('staging',play).extra?.androidPush,true)
  assert.equal(plugin(dev,'expo-notifications').enableRemoteNotifications,false)
  assert.equal(plugin(trial,'expo-notifications').enableRemoteNotifications,true)
  assert.equal(plugin(trial,'expo-notifications').mode,'development')
  const noProject = { ...example, USKOCI_EAS_PROJECT_ID:'' }
  assert.equal(plugin(config('staging',noProject),'expo-notifications').enableRemoteNotifications,false)
  assert.throws(() => config('play',example))
  assert.throws(() => config('appstore',noProject))
  assert.throws(() => config('appstore',{ ...example, USKOCI_API_URL:'http://127.0.0.1' }))
  assert.throws(() => config('appstore',{ ...example, USKOCI_IOS_BUILD_NUMBER:'1.2222' }))
  assert.throws(() => config('production',example))
})

test('all system permission prompts are localized and no plugin requests recording in the background', () => {
  const app = config('local')
  const usage = ['NSLocationWhenInUseUsageDescription','NSMicrophoneUsageDescription',
    'NSPhotoLibraryUsageDescription','NSSpeechRecognitionUsageDescription'].sort()
  const languages = ['sr-Latn','sr-Cyrl','bs','hr','sl','mk','sq','en']
  assert.deepEqual(Object.keys(app.locales ?? {}),languages)
  assert.deepEqual(plugin(app,'expo-localization').supportedLocales,{ ios:languages })
  for (const lang of languages) {
    const locale = app.locales?.[lang]
    assert.ok(locale && typeof locale === 'object')
    assert.deepEqual(Object.keys(locale),['ios'])
    assert.deepEqual(Object.keys(locale.ios).sort(),usage)
    for (const name of usage) assert.ok(locale.ios[name].trim().length >= 30)
  }
  for (const name of usage) assert.equal(app.ios?.infoPlist?.[name],locales['sr-Latn'].ios[name])
  const picker = plugin(app,'expo-image-picker')
  const audio = plugin(app,'expo-audio')
  assert.equal(picker.cameraPermission,false)
  assert.equal(picker.microphonePermission,audio.microphonePermission)
  assert.equal(audio.recordAudioAndroid,true)
  assert.equal(audio.enableBackgroundRecording,false)
  assert.equal(audio.enableBackgroundPlayback,false)
  assert.equal(plugin(app,'expo-secure-store').faceIDPermission,false)
  assert.equal(plugin(app,'expo-notifications').enableBackgroundRemoteNotifications,false)
  const location = plugin(app,'expo-location')
  for (const key of ['locationAlwaysPermission','locationAlwaysAndWhenInUsePermission',
    'locationFullAccuracyPermission','motionUsagePermission','isIosBackgroundLocationEnabled',
    'isAndroidBackgroundLocationEnabled','isAndroidForegroundServiceEnabled']) assert.equal(location[key],false)
  const denied = app.android?.blockedPermissions
  for (const p of ['CAMERA','ACCESS_BACKGROUND_LOCATION','USE_BIOMETRIC','READ_MEDIA_IMAGES']) {
    assert.ok(denied?.includes('android.permission.'+p))
  }
  assert.ok(!denied?.includes('android.permission.RECORD_AUDIO'))
})
