import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const folder = new URL('../../modules/uskoci-play-update/', import.meta.url)
const read = (path: string) => readFileSync(new URL(path,folder),'utf8')
const moduleName = 'expo.modules.uskociplayupdate.PlayUpdateModule'
const code = read('android/src/main/java/' + moduleName.replaceAll('.','/') + '.kt')

test('Expo discovers the Android-only Play bridge with no extra app permissions', () => {
  assert.deepEqual(JSON.parse(read('expo-module.config.json')), {
    platforms:['android'], android:{ modules:[moduleName] },
  })
  assert.match(read('android/build.gradle'),/com\.google\.android\.play:app-update:2\.1\.0\b/)
  assert.doesNotMatch(read('android/src/main/AndroidManifest.xml'),/<uses-permission|<queries/)
  assert.match(code,/Name\("UskociPlayUpdate"\)/)
  assert.deepEqual([...code.matchAll(/AsyncFunction\("(\w+)"\)/g)].map(m=>m[1]),['check','start','complete'])
  assert.match(code,/Events\("onState"\)/)
  assert.match(code,/mapOf\("state" to state, "versionCode" to version\)/)
})

test('only the Play install can offer a flexible update and the check cannot start it', () => {
  assert.match(code,/getInstallSourceInfo\(name\)\.installingPackageName/)
  assert.match(code,/getInstallerPackageName\(name\)/)
  assert.match(code,/installer != "com\.android\.vending"\) return null[\s\S]+AppUpdateManagerFactory\.create/)
  assert.match(code,/AppUpdateType\.FLEXIBLE/)
  assert.doesNotMatch(code,/AppUpdateType\.IMMEDIATE|setAllowAssetPackDeletion|https?:\/\/|android\.util\.Log/)
  assert.match(code,/AsyncFunction\("check"\).*inspect\(promise, false\)/)
  assert.match(code,/isUpdateTypeAllowed\(options\)[\s\S]+if \(!start\) return[\s\S]+startUpdateFlow\(/)
  assert.equal(code.match(/\.startUpdateFlow\(/g)?.length,1)
  assert.equal(code.match(/\.completeUpdate\(/g)?.length,1)
  assert.match(code,/private fun complete\([\s\S]+state != "downloaded"[\s\S]+\.completeUpdate\(/)
  assert.match(code,/OnDestroy[\s\S]+unregisterListener\(listener\)/)
})
