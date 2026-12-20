'use strict';
const { AndroidConfig, withAndroidManifest, withDangerousMod, withAppBuildGradle } = require('expo/config-plugins');
const fs = require('node:fs/promises');
const path = require('node:path');

// The local build only talks cleartext over the device's loopback port (adb reverse).
module.exports = function androidPolicy(config, { local, play }) {
  config = withAndroidManifest(config, mod => {
    const app = AndroidConfig.Manifest.getMainApplicationOrThrow(mod.modResults);
    app.$['android:networkSecurityConfig'] = '@xml/uskoci_network';
    app.$['android:usesCleartextTraffic'] = 'false';
    return mod;
  });
  config = withDangerousMod(config, ['android', async mod => {
    const res = path.join(mod.modRequest.platformProjectRoot, 'app/src/main/res/xml');
    await fs.mkdir(res, { recursive: true });
    const loopback = '<domain-config cleartextTrafficPermitted="true"><domain includeSubdomains="false">127.0.0.1</domain><domain includeSubdomains="false">localhost</domain></domain-config>';
    await fs.writeFile(path.join(res, 'uskoci_network.xml'),
      '<network-security-config><base-config cleartextTrafficPermitted="false"/>' +
      (local ? loopback : '') + '</network-security-config>\n');
    return mod;
  }]);
  if (!play) return config;
  return withAppBuildGradle(config, mod => {
    const source = mod.modResults.contents;
    if (source.includes('signingConfigs.uskociUpload')) return mod;
    const release = /(release\s*\{[^{}]*?signingConfig\s+)signingConfigs\.debug/;
    if (!release.test(source) || !source.includes('signingConfigs {')) throw Error('Check Android signing template');
    mod.modResults.contents = source.replace(release, '$1signingConfigs.uskociUpload')
      .replace('signingConfigs {', [
        'signingConfigs {',
        '        uskociUpload {',
        '            storeFile file(providers.environmentVariable("USKOCI_UPLOAD_STORE").get())',
        '            storePassword providers.environmentVariable("USKOCI_UPLOAD_STORE_PASSWORD").get()',
        '            keyAlias providers.environmentVariable("USKOCI_UPLOAD_ALIAS").get()',
        '            keyPassword providers.environmentVariable("USKOCI_UPLOAD_KEY_PASSWORD").get()',
        '        }'
      ].join('\n'));
    return mod;
  });
};
