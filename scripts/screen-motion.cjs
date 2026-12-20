const fs = require('node:fs/promises')
const path = require('node:path')

// Android native-stack picks these pairs for open and pop. Keep both
// sides on one timeline so the previous screen never blocks a tap.
module.exports = async function writeMotion(res) {
  const dir = path.join(res, 'anim')
  await fs.mkdir(dir, {recursive:true})
  const part = async (name, ms, axis, start, end, from, to) => {
    const easing = from < to ? 'linear_out_slow_in' : 'fast_out_slow_in'
    const translate = axis ? '  <translate android:from'+axis+'Delta="'+start+'%" android:to'+axis+'Delta="'+end+'%"/>\n' : ''
    const xml = '<?xml version="1.0" encoding="utf-8"?>\n' +
      '<set xmlns:android="http://schemas.android.com/apk/res/android" android:shareInterpolator="true" ' +
      'android:interpolator="@android:interpolator/'+easing+'" android:duration="'+ms+'">\n' +
      translate + '  <alpha android:fromAlpha="'+from+'" android:toAlpha="'+to+'"/>\n</set>\n'
    await fs.writeFile(path.join(dir,'rns_'+name+'.xml'),xml)
  }
  await part('ios_from_right_foreground_open',205,'X',9,0,0,1)
  await part('ios_from_right_background_open',205,'X',0,-2,1,.91)
  await part('ios_from_right_foreground_close',165,'X',0,8,1,0)
  await part('ios_from_right_background_close',165,'X',-2,0,.91,1)
  await part('fade_from_bottom',212,'Y',4,0,0,1)
  await part('no_animation_350',212,'',0,0,1,1)
  await part('fade_to_bottom',164,'Y',0,3,1,0)
  await part('no_animation_250',164,'',0,0,1,1)
}
