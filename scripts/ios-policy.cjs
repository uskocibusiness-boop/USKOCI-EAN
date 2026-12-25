'use strict';
const { IOSConfig, withAndroidManifest, withInfoPlist, withEntitlementsPlist } = require('expo/config-plugins');

// Never use the other store's release settings by explicitly overriding the platform.
module.exports = function iosPolicy(config, { target, iosPush }) {
  if (target === 'appstore') {
    config = withAndroidManifest(config, () => { throw Error('Android releases require USKOCI_TARGET=play'); });
  }
  config = withInfoPlist(config, mod => {
    if (target === 'play') throw Error('iOS releases require USKOCI_TARGET=appstore');
    const info = mod.modResults;
    // Local and staging share the unlocked Android config. Keep the iPhone policy on every iOS build.
    info.UISupportedInterfaceOrientations = [...IOSConfig.Orientation.PORTRAIT_ORIENTATIONS];
    // The native template may allow LAN traffic. Only the local simulator uses loopback HTTP.
    info.NSAppTransportSecurity = {
      NSAllowsArbitraryLoads: false,
      ...(target === 'local' && { NSAllowsLocalNetworking: true }),
    };
    return mod;
  });
  return withEntitlementsPlist(config, mod => {
    if (!iosPush) delete mod.modResults['aps-environment'];
    return mod;
  });
};
