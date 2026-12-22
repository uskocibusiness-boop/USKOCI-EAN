import { validPoint } from './geometry.ts'
import type { DeviceLocation, MapPoint } from './types.ts'

type Permission = { granted: boolean; canAskAgain: boolean }
type Reader = {
  permission(): Promise<Permission>
  request(): Promise<Permission>
  enabled(): Promise<boolean>
  locate(): Promise<{ coords: MapPoint & { accuracy: number | null } }>
}

export async function readOnce(reader: Reader, timeoutMs = 15_000): Promise<DeviceLocation> {
  let timer: ReturnType<typeof setTimeout> | undefined
  try {
    let permission = await reader.permission()
    if (!permission.granted && permission.canAskAgain) permission = await reader.request()
    if (!permission.granted) return { status: 'denied' }
    if (!await reader.enabled()) return { status: 'disabled' }
    const result = await Promise.race([
      reader.locate(),
      new Promise<null>(resolve => { timer = setTimeout(() => resolve(null), timeoutMs) }),
    ])
    if (!result || !validPoint(result.coords)) return { status: 'unavailable' }
    const { latitude, longitude, accuracy } = result.coords
    const precision = accuracy !== null && Number.isFinite(accuracy) && accuracy >= 0 ? accuracy : null
    return { status: 'ok', point: { latitude, longitude }, accuracy: precision }
  } catch {
    return { status: 'unavailable' }
  } finally {
    if (timer !== undefined) clearTimeout(timer)
  }
}

/** Call only from an explicit user action. No watcher, reverse geocoding, persistence or network upload. */
export async function readDeviceLocation(purpose: 'nearby' | 'pin'): Promise<DeviceLocation & { reduced?: boolean }> {
  try {
    const location = await import('expo-location')
    let precise = false
    const assess = (grant: Awaited<ReturnType<typeof location.getForegroundPermissionsAsync>>) => {
      precise = purpose === 'pin' && (grant.android?.accuracy === 'fine' || grant.ios?.accuracy === 'full')
      return grant
    }
    const result = await readOnce({
      permission: async () => assess(await location.getForegroundPermissionsAsync()),
      request: async () => {
        if (purpose === 'pin') return assess(await location.requestForegroundPermissionsAsync())
        const { Location, RequestPermissionsAccuracyOption } = await import('expo-location/next')
        return Location.requestForegroundPermissions({ accuracy: RequestPermissionsAccuracyOption.REDUCED })
      },
      enabled: location.hasServicesEnabledAsync,
      locate: () => location.getCurrentPositionAsync({
        accuracy: precise ? location.Accuracy.High : location.Accuracy.Balanced, mayShowUserSettingsDialog: false,
      }),
    })
    return result.status === 'ok' && !precise ? { ...result, reduced: true } : result
  } catch {
    return { status: 'unavailable' }
  }
}
