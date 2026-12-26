import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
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
const androidClient = { ...example, USKOCI_GOOGLE_SERVICES:'fixture.json' }
const play = { ...androidClient, USKOCI_APP_VERSION:'1.2.3', USKOCI_VERSION_CODE:'123' }
const appstore = { ...example, USKOCI_APP_VERSION:'1.2.3', USKOCI_IOS_BUILD_NUMBER:'12.2' }
const folder = fileURLToPath(root)
const services = (...packages: string[]) => JSON.stringify({
  project_info: { project_number:'100000000000', project_id:'synthetic' },
  client: packages.map((package_name,index) => ({
    client_info: { mobilesdk_app_id:'1:100000000000:android:000'+index, android_client_info:{ package_name } },
  })),
})
const fixture = services('rs.uskoci.preview','rs.uskoci.staging','rs.uskoci')

// No reference to process.env, real native folders, the filesystem client or a real service.
function config(target: string, vars: Record<string,string> = {}, android: string|null = fixture): ExpoConfig {
  const exports: { default?: ExpoConfig } = {}
  runInNewContext(code,{ exports, __dirname:folder, process:{ env:{ ...vars, USKOCI_TARGET:target } },
    require(name: string) {
      if (name === './scripts/ios-locales.json') return locales
      if (name === 'node:path') return { resolve }
      if (name === 'node:fs') return { readFileSync: (path:string) => {
        assert.ok(vars.USKOCI_GOOGLE_SERVICES)
        assert.equal(path,resolve(folder,vars.USKOCI_GOOGLE_SERVICES))
        if (android===null) throw Error('private-fixture-path')
        return android
      } }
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

for (const [target,input] of [['local',{}],['staging',example],['play',play]] as const) {
  test(target+' handles font scaling and orientation without changing intent filters',async()=>{
    const require = createRequire(import.meta.url)
    const { AndroidConfig } = require('expo/config-plugins')
    const policy = require('../../scripts/android-policy.cjs')
    const app = config(target,input)
    const plugins = AndroidConfig.Orientation.withOrientation(policy(app,plugin(app,'./scripts/android-policy.cjs')))
    const filters = [{action:[{$:{'android:name':'android.intent.action.MAIN'}}]}]
    const changes = target==='staging' ? 'fontScale|orientation|screenSize' : 'keyboard|orientation|screenSize|uiMode'
    const activity = { $:{'android:name':'.MainActivity','android:screenOrientation':'portrait','android:configChanges':changes},
      'intent-filter':structuredClone(filters) }
    const application = { $:{'android:name':'.MainApplication'}, activity:[activity] }
    const result = await plugins.mods.android.manifest({
      ...plugins, modRequest:{platform:'android',modName:'manifest'},
      modResults:{manifest:{application:[application]}},
    })
    const main = AndroidConfig.Manifest.getMainActivityOrThrow(result.modResults)
    assert.equal(main.$['android:screenOrientation'],'unspecified')
    assert.equal(main.$['android:configChanges'],target==='staging' ? changes : changes+'|fontScale')
    assert.deepEqual(main['intent-filter'],filters)
    assert.equal(app.orientation,'default')
  })
}

for (const [target,input] of [['local',{}],['staging',example],['appstore',appstore]] as const) {
  test(target+' keeps both portrait orientations on iOS',async()=>{
    const require = createRequire(import.meta.url)
    const { IOSConfig } = require('expo/config-plugins')
    const policy = require('../../scripts/ios-policy.cjs')
    const app = config(target,input)
    const plugins = IOSConfig.Orientation.withOrientation(policy(app,plugin(app,'./scripts/ios-policy.cjs')))
    const {modResults} = await plugins.mods.ios.infoPlist({
      ...plugins, modRequest:{platform:'ios',modName:'infoPlist'}, modRawConfig:app,
      modResults:{...app.ios?.infoPlist},
    })
    assert.deepEqual(modResults.UISupportedInterfaceOrientations,[
      'UIInterfaceOrientationPortrait','UIInterfaceOrientationPortraitUpsideDown',
    ])
    assert.equal(app.ios?.supportsTablet,false)
  })
}

test('Android leaves Back dispatch to the system version supported by ReactActivity', async () => {
  const require = createRequire(import.meta.url)
  const policy = require('../../scripts/android-policy.cjs')
  const { AndroidConfig } = require('expo/config-plugins')
  for (const local of [true, false]) {
    const app = local ? config('local') : config('play', play)
    // Expo applies its Android defaults before our manifest mod.
    const plugins = AndroidConfig.PredictiveBackGesture.withPredictiveBackGesture(
      policy(app, { local, play: !local }))
    const attrs = { 'android:name': '.MainApplication' }
    const activity = [{ $: { 'android:name': '.MainActivity' } }]
    const result = await plugins.mods.android.manifest({
      ...plugins, modRequest: { platform: 'android', modName: 'manifest' },
      modResults: { manifest: { application: [{ $: attrs, activity }] } },
    })
    assert.equal(AndroidConfig.Manifest.getMainActivityOrThrow(result.modResults).$['android:configChanges'],'fontScale')
    assert.ok('android:networkSecurityConfig' in attrs)
    assert.ok(!('android:enableOnBackInvokedCallback' in attrs))
  }
})

test('app stores use separate native targets and production redirects, never trial redirects', () => {
  const app = config('appstore',appstore)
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
    assert.equal(prefix,config(target,target==='appstore'?appstore:play).scheme+'://auth')
    assert.equal(confirmationCode(raw,target),code)
    assert.equal(confirmationCode(raw+'#access_token=x',target),undefined)
    for (const other of ['local','staging','appstore','play'] as Channel[]) {
      if (confirmationTarget(other)!==prefix) assert.equal(confirmationCode(raw,other),undefined)
    }
  }
  assert.equal(confirmationTarget('appstore'),'uskociapp://auth')
})

test('Android only accepts an exact package in the supplied Firebase client list',()=>{
  for (const [target,id,wrong] of [
    ['staging','rs.uskoci.staging','rs.uskoci'],['play','rs.uskoci','rs.uskoci.staging'],
  ] as const) {
    for (const input of [services('rs.uskoci.preview'),services(wrong),services(id+'.other'),services(id.toUpperCase()),
      services(),JSON.stringify({client:[{client_info:{package_name:id}}]}),
      JSON.stringify({type:'service_account',private_key:'private-fixture-value',...JSON.parse(services(id))}),
      '{private-fixture-value','null',null]) {
      assert.throws(()=>config(target,play,input),(error:Error)=>{
        assert.ok(error.message.includes('USKOCI_GOOGLE_SERVICES'))
        assert.ok(error.message.includes(id))
        assert.doesNotMatch(error.message,/private-fixture|fixture\.json|\.preview/)
        return true
      })
    }
    for(const file of ['./config/test-services.json',resolve(folder,'..','tmp','eas-file')]) {
      const build=config(target,{...play,USKOCI_GOOGLE_SERVICES:file},'\uFEFF'+services(wrong,id))
      assert.equal(build.android?.googleServicesFile,file)
      assert.equal(build.extra?.androidPush,true)
      assert.doesNotMatch(JSON.stringify(build),/mobilesdk_app_id|100000000000/)
    }
  }
})

test('optional trial setup stays optional and non-Android targets do not read a stray file',()=>{
  assert.equal(config('local',play,null).android?.googleServicesFile,undefined)
  assert.equal(config('appstore',{...appstore,USKOCI_GOOGLE_SERVICES:'fixture.json'},null).android,undefined)
  const trial=config('staging',example,null)
  assert.equal(trial.android?.googleServicesFile,undefined)
  assert.equal(trial.extra?.androidPush,false)
  const noProject={...play,USKOCI_EAS_PROJECT_ID:''}
  assert.equal(config('staging',noProject,services('rs.uskoci.staging')).extra?.androidPush,false)
  assert.throws(()=>config('staging',noProject,services('rs.uskoci.preview')),/USKOCI_GOOGLE_SERVICES/)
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
  assert.throws(() => config('play',{...example,USKOCI_VERSION_CODE:'123',USKOCI_APP_VERSION:'1.2.3'}),/Firebase/)
  assert.throws(() => config('appstore',{...appstore,USKOCI_EAS_PROJECT_ID:''}),/EAS project ID/)
  assert.throws(() => config('appstore',{ ...appstore, USKOCI_API_URL:'http://127.0.0.1' }),/matching endpoint/)
  assert.throws(() => config('appstore',{ ...appstore, USKOCI_IOS_BUILD_NUMBER:'1.2222' }),/Invalid iOS build number/)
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

test('the Play release uses the intended build number, version label and explicit sign-in providers', () => {
  const android = config('play',{ ...play, USKOCI_VERSION_CODE:'46',USKOCI_APP_VERSION:'1.0.1',
    USKOCI_GOOGLE_SIGNIN:'1',USKOCI_APPLE_SIGNIN:'0' })
  assert.equal(android.android?.versionCode,46)
  assert.equal(android.version,'1.0.1')
  assert.deepEqual(android.extra?.signIn,{google:true,apple:false})
  assert.ok((plugin(android,'expo-font').fonts as string[]).includes('./assets/fonts/GoogleSans-Medium.ttf'))
  assert.ok(!(plugin(config('play',play),'expo-font').fonts as string[]).some(path => path.includes('GoogleSans')))
  assert.equal(config('play',{...play,USKOCI_VERSION_CODE:'2100000000'}).android?.versionCode,2100000000)
})

test('one store never validates the unused build-number input of the other store', () => {
  const ios = config('appstore',{ ...appstore, USKOCI_IOS_BUILD_NUMBER:'7',USKOCI_VERSION_CODE:'' })
  assert.equal(ios.ios?.buildNumber,'7')
  assert.equal(ios.android,undefined)
  const android = config('play',{ ...play, USKOCI_VERSION_CODE:'52',USKOCI_IOS_BUILD_NUMBER:'' })
  assert.equal(android.android?.versionCode,52)
  assert.equal(android.ios,undefined)
  for (const t of ['staging','local']) {
    assert.throws(()=>config(t,{ ...example,USKOCI_VERSION_CODE:'' }),/Invalid version code/)
    assert.throws(()=>config(t,{ ...example,USKOCI_IOS_BUILD_NUMBER:'' }),/Invalid iOS build number/)
  }
})

for (const [target,client,build,other] of [
  ['play',androidClient,'USKOCI_VERSION_CODE','USKOCI_IOS_BUILD_NUMBER'],
  ['appstore',example,'USKOCI_IOS_BUILD_NUMBER','USKOCI_VERSION_CODE'],
] as const) {
  test(target+' requires its own build number and an explicit version',()=>{
    assert.throws(()=>config(target,client),/USKOCI_/)
    assert.throws(()=>config(target,{...client,[build]:'11'}),/USKOCI_APP_VERSION/)
    for(const mix of [{},{[other]:'11'}]) {
      assert.throws(()=>config(target,{...client,USKOCI_APP_VERSION:'1.2.3',...mix}),new RegExp(build))
    }
    assert.equal(config(target,{...client,USKOCI_APP_VERSION:'1.2.3',[build]:'11'}).version,'1.2.3')
  })
}

test('local development and the staging phone workflow still accept a missing version label',()=>{
  const local=config('local')
  assert.equal(local.version,'1.0.0')
  assert.equal(local.android?.versionCode,45)
  assert.equal(local.ios?.buildNumber,'1')
  const phone=config('staging',{...example,USKOCI_VERSION_CODE:'123'})
  assert.equal(phone.version,'1.0.0')
  assert.equal(phone.android?.versionCode,123)
  assert.equal(phone.ios?.buildNumber,'1')
})

test('only an explicitly supplied short source ID is displayed in the public config',()=>{
  const sha='A123BCDe'.repeat(5)
  for(const [target,input] of [['local',{}],['staging',example],['play',play],['appstore',appstore]] as const) {
    assert.equal(config(target,{...input,GITHUB_SHA:sha}).extra?.sourceRevision,undefined)
    for(const length of [7,12,40]) {
      const app=config(target,{...input,USKOCI_SOURCE_SHA:sha.slice(0,length)})
      assert.equal(app.extra?.sourceRevision,sha.slice(0,Math.min(length,12)).toLowerCase())
      assert.ok(!JSON.stringify(app).toLowerCase().includes(sha.toLowerCase()))
    }
  }
  for(const bad of ['','123456','12345678-abcd','1234567890abc','1234xyz','abcdef1 ','fixture-private-path']) {
    assert.throws(()=>config('local',{USKOCI_SOURCE_SHA:bad}),(error:Error)=>{
      assert.match(error.message,/USKOCI_SOURCE_SHA/)
      assert.doesNotMatch(error.message,/fixture-private-path/)
      return true
    })
  }
})

test('About shows only the current platform number, and omits an absent source ID',()=>{
  const view=ts.transpileModule(readFileSync(new URL('src/account/privacy.tsx',root),'utf8'),{
    fileName:'privacy.tsx', compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
  }).outputText
  function version(os:string,expoConfig:ExpoConfig) {
    const exports={} as typeof import('../../src/account/privacy.tsx')
    const lines:string[]=[]
    function jsx(type:unknown,props:{children:unknown}) {
      if(type==='text') lines.push([props.children].flat().join(''))
    }
    const modules:Record<string,unknown>={
      react:{useState:()=>[]},'react/jsx-runtime':{jsx,jsxs:jsx},
      'react-native':{Platform:{OS:os},StyleSheet:{create:(style:unknown)=>style}},
      'expo-constants':{__esModule:true,default:{expoConfig}},'@/i18n':{useT:()=>String},
      '@/ui/controls':{T:'text'},'@/ui/theme':{color:{}},'@/places':{placeAttribution:{}},
    }
    runInNewContext(view,{exports,require:(name:string)=>modules[name]??{}},{timeout:2000})
    exports.AboutScreen()
    return lines.find(line=>line.includes('Verzija'))
  }
  const both=config('staging',{...play,USKOCI_IOS_BUILD_NUMBER:'12.2'})
  assert.equal(version('android',both),'Verzija · 1.2.3 (123)')
  assert.equal(version('ios',both),'Verzija · 1.2.3 (12.2)')
  assert.equal(version('android',config('play',{...play,USKOCI_SOURCE_SHA:'123abcd'})),'Verzija · 1.2.3 (123) · 123abcd')
  assert.equal(version('ios',config('appstore',{...appstore,USKOCI_SOURCE_SHA:'ABCd123'})),'Verzija · 1.2.3 (12.2) · abcd123')
})

test('mistyped release options cannot quietly change sign-in methods or the store version', () => {
  for (const value of ['0','00','-4','+3','4e1','45.0',' 48','46 ','47.5','2100000001','']) {
    assert.throws(()=>config('play',{...play,USKOCI_VERSION_CODE:value}),/Invalid version code/)
  }
  for (const value of ['','1.2','0.01.1','1.0.0-beta','1a.0.0','1.0.0 ']) {
    assert.throws(()=>config('play',{...play,USKOCI_APP_VERSION:value}),/USKOCI_APP_VERSION/)
  }
  for (const flag of ['USKOCI_GOOGLE_SIGNIN','USKOCI_APPLE_SIGNIN']) {
    for (const value of ['true','yes','2','1 ']) {
      assert.throws(()=>config('play',{...play,[flag]:value}),new RegExp(flag))
    }
  }
})
