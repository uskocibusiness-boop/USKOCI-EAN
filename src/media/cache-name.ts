// Relative to the app's private cache. Never consider a picker original or a caller-supplied path.
const recording = /^(?:Audio\/|ExpoAudio\/)?uskoci-media-[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\.m4a$/
const photo = /^uskoci-media-[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\.jpg$/

export function isPrivateMediaCacheFile(relative: string) {
  return recording.test(relative) || photo.test(relative)
}
