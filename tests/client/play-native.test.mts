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
  assert.deepEqual([...code.matchAll(/AsyncFunction\("(\w+)"\)/g)].map(m=>m[1]),['check','start','startHome','complete'])
  assert.match(code,/Events\("onState"\)/)
  assert.match(code,/mapOf\("state" to state, "versionCode" to version,\s+"homeOnly" to \(homeOnly \|\|/)
  assert.match(code,/state == "downloading" && immediateVersion\(\) == version/)
})

test('only the Play install can offer an update and the check cannot start it', () => {
  assert.match(code,/getInstallSourceInfo\(name\)\.installingPackageName/)
  assert.match(code,/getInstallerPackageName\(name\)/)
  assert.match(code,/installer != "com\.android\.vending"\) return null[\s\S]+AppUpdateManagerFactory\.create/)
  assert.match(code,/AppUpdateType\.FLEXIBLE/)
  assert.doesNotMatch(code,/setAllowAssetPackDeletion|https?:\/\/|android\.util\.Log/)
  assert.match(code,/AsyncFunction\("check"\).*inspect\(promise, false\)/)
  assert.match(code,/isUpdateTypeAllowed\(flexible\)[\s\S]+if \(!start\) return[\s\S]+startUpdateFlow\(/)
  assert.equal(code.match(/\.startUpdateFlow\(/g)?.length,1)
  assert.equal(code.match(/\.completeUpdate\(/g)?.length,1)
  assert.match(code,/private fun complete\([\s\S]+state != "downloaded"[\s\S]+\.completeUpdate\(/)
  assert.match(code,/OnDestroy[\s\S]+unregisterListener\(listener\)/)
})

test('immediate requires the explicit Home entry, a current version and fresh Play permission',()=>{
  assert.match(code,/AsyncFunction\("start"\).*inspect\(promise, true\)/)
  assert.match(code,/AsyncFunction\("startHome"\).*inspect\(promise, true, true\)/)
  assert.match(code,/Function\("leaveHome"\) \{ freshHome = false \}/)
  assert.match(code,/AppUpdateOptions\.defaultOptions\(AppUpdateType\.IMMEDIATE\)/)
  assert.match(code,/freshHome && info\.isUpdateTypeAllowed\(immediate\)/)
  assert.match(code,/if \(!start\) return[\s\S]+if \(home && !freshHome\)[\s\S]+if \(home && allowImmediate\) immediate else flexible/)
  assert.match(code,/if \(start && version != offered\)[\s\S]+foreground\(\)[\s\S]+play\.startUpdateFlow\(/)
})

test('active flexible progress is preserved, immediate resume requires the prior chosen version',()=>{
  assert.match(code,/if \(ongoing\)[\s\S]+info\.installStatus\(\)[\s\S]+immediateVersion\(\) == offered/)
  assert.match(code,/if \(!managed \|\|[\s\S]+finish\(promise, next \?: "unavailable"\)/)
  assert.match(code,/!allowImmediate \|\| status == InstallStatus\.INSTALLING/)
  assert.match(code,/state == "downloaded" && version == offered/)
  assert.match(code,/status == "downloaded" && immediateVersion\(\) == version\) "downloading"/)
  assert.match(code,/state != "downloaded" \|\| play == null \|\| immediateVersion\(\) == version/)
  assert.match(code,/rememberImmediate\(if \(options === immediate\) version else 0\)/)
  assert.match(code,/result\.result == Activity\.RESULT_CANCELED -> "cancelled"/)
  assert.equal(code.match(/\.appUpdateInfo\b/g)?.length,1)
})

test('a suspended, destroyed or unfocused Activity cannot launch an old request',()=>{
  assert.match(code,/!it\.isFinishing && !it\.isDestroyed && it\.hasWindowFocus\(\)/)
  assert.match(code,/OnActivityEntersBackground[\s\S]+entry\+\+/)
  assert.match(code,/OnActivityDestroys[\s\S]+pending\?\.let \{ finish\(it,/)
  assert.match(code,/val atEntry = entry[\s\S]+if \(atEntry != entry\)[\s\S]+val activity = foreground\(\)[\s\S]+play\.startUpdateFlow\(/)
  assert.match(code,/foreground\(\) == null[\s\S]+play\.completeUpdate\(\)/)
})

test('leaving the originating screen revokes delayed starts in either mode without stopping a download',()=>{
  assert.match(code,/Function\("leaveScreen"\) \{ onMain \{ entry\+\+ \} \}/)
  assert.match(code,/val atEntry = entry[\s\S]+play\.appUpdateInfo[\s\S]+if \(atEntry != entry\) return@addOnCompleteListener finish\(promise, "cancelled"\)[\s\S]+val options = if \(home && allowImmediate\) immediate else flexible[\s\S]+play\.startUpdateFlow\(/)
  assert.doesNotMatch(code.slice(code.indexOf('play.startUpdateFlow(')),/atEntry|entry\+\+/)
})
