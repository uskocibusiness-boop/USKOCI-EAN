import { validPoint } from './geometry.ts'
import type { DeviceLocation, MapPoint } from './types.ts'

type Permission = { granted: boolean; canAskAgain: boolean }
type Reader = {
  permission(): Promise<Permission>
  request(): Promise<Permission>
  enabled(): Promise<boolean>
  locate(): Promise<{ coords: MapPoint & { accuracy: number | null } }>
}

type LoadReader = (check: () => void) => Promise<Reader>

export async function readOnce(source: Reader | LoadReader, timeoutMs = 15_000): Promise<DeviceLocation> {
  // One budget from the tap, including lazy imports and the permission sheet.
  // A native answer can arrive before a delayed JS timer on resume.
  const deadline = Date.now() + timeoutMs
  let stopped = false
  let timer: ReturnType<typeof setTimeout> | undefined
  const check = () => {
    if (stopped || Date.now() >= deadline) throw Error('LOCATION_TIMEOUT')
  }
  const read = async (): Promise<DeviceLocation> => {
    const reader = typeof source === 'function' ? await source(check) : source
    check()
    let permission = await reader.permission()
    check()
    if (permission.granted === false && permission.canAskAgain === true) {
      permission = await reader.request()
      check()
    }
    if (permission.granted !== true) return { status: 'denied' }
    const enabled = await reader.enabled()
    check()
    if (enabled !== true) return { status: 'disabled' }
    const result = await reader.locate()
    check()
    if (!result || !validPoint(result.coords)) return { status: 'unavailable' }
    const { latitude, longitude, accuracy } = result.coords
    const precision = accuracy !== null && Number.isFinite(accuracy) && accuracy >= 0 ? accuracy : null
    return { status: 'ok', point: { latitude, longitude }, accuracy: precision }
  }
  try {
    const timeout = new Promise<DeviceLocation>(resolve => {
      timer = setTimeout(() => {
        stopped = true
        resolve({ status: 'unavailable' })
      }, timeoutMs)
    })
    return await Promise.race([read(), timeout])
  } catch {
    return { status: 'unavailable' }
  } finally {
    stopped = true
    if (timer !== undefined) clearTimeout(timer)
  }
}

/** Call only from an explicit user action. No watcher, reverse geocoding, persistence or network upload. */
export async function readDeviceLocation(purpose: 'nearby' | 'pin'): Promise<DeviceLocation & { reduced?: boolean }> {
  let precise = false
  const result = await readOnce(async check => {
    const location = await import('expo-location')
    const assess = (grant: Awaited<ReturnType<typeof location.getForegroundPermissionsAsync>>) => {
      precise = purpose === 'pin' && (grant.android?.accuracy === 'fine' || grant.ios?.accuracy === 'full')
      return grant
    }
    return {
      permission: async () => assess(await location.getForegroundPermissionsAsync()),
      request: async () => {
        if (purpose === 'pin') return assess(await location.requestForegroundPermissionsAsync())
        const { Location, RequestPermissionsAccuracyOption } = await import('expo-location/next')
        check()
        return Location.requestForegroundPermissions({ accuracy: RequestPermissionsAccuracyOption.REDUCED })
      },
      enabled: location.hasServicesEnabledAsync,
      locate: () => location.getCurrentPositionAsync({
        accuracy: precise ? location.Accuracy.High : location.Accuracy.Balanced, mayShowUserSettingsDialog: false,
      }),
    }
  })
  return result.status === 'ok' && !precise ? { ...result, reduced: true } : result
}
