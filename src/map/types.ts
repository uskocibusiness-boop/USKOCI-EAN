export type MapPoint = Readonly<{ latitude: number; longitude: number }>
export type MapBounds = Readonly<{ west: number; south: number; east: number; north: number }>

/** Center and bounds refer to the visible area between the screen controls. */
export type MapCamera = Readonly<{ center: MapPoint; zoom: number }>
export type MapViewport = MapCamera & Readonly<{ bounds: MapBounds; frame: MapBounds }>
export type MapInsets = Readonly<{ top?: number; bottom?: number; left?: number; right?: number }>
export type MapCommand = Readonly<{ key: string | number; nearby?: true }> & (
  | MapCamera
  | Readonly<{ fit: readonly MapPoint[]; maxZoom?: number }>
)
export type CameraReason = 'initial' | 'command' | 'nearby' | 'gesture' | 'cluster' | 'layout'

/** A public marker must already be coarsened on the server. Do not pass a full job object. */
export type MapMarker = MapPoint & Readonly<{
  id: string
  price?: string | null
  /** Number of tasks represented by a server-side bucket. Defaults to one. */
  count?: number
  /** Only on a route preview. */
  role?: 'start' | 'end'
}>

export type DeviceLocation =
  | { status: 'ok'; point: MapPoint; accuracy: number | null }
  | { status: 'denied' | 'disabled' | 'unavailable' }

export type TaskMapProps = Readonly<{
  mode: 'browse' | 'preview' | 'pick'
  initialCamera: MapCamera
  /** Each key is consumed once. Keep the previous key when the screen rerenders. */
  command?: MapCommand | null
  insets?: MapInsets
  /** Fixed clearance above the collapsed list. Raised sheets cover the source button. */
  creditsBottom?: number
  markers?: readonly MapMarker[]
  selectedId?: string | null
  /** Ephemeral device position. Excluded from task clusters, selection and automatic centering. */
  me?: MapPoint | null
  /** Artwork in pick mode. */
  pinRole?: 'start' | 'end'
  interactive?: boolean
  onSelect?: (id: string) => void
  onCluster?: (ids: string[]) => void
  onClear?: () => void
  onCamera?: (viewport: MapViewport, reason: CameraReason) => void
  /** A local candidate, never a confirmation or a save. */
  onPick?: (point: MapPoint) => void
  onPinTouch?: (pressed: boolean) => void
  /** The start reason lets a browse gesture cancel pending programmatic movement. */
  onMoving?: (moving: boolean, reason?: CameraReason) => void
  onCommandHandled?: (key: string | number) => void
  onStatus?: (status: 'loading' | 'ready' | 'error') => void
  testID?: string
}>
