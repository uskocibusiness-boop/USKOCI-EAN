import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { ActivityIndicator, StyleSheet, View } from 'react-native';
import { useFocusEffect } from 'expo-router';
import Constants from 'expo-constants';
import { runOnJS, useAnimatedReaction } from 'react-native-reanimated';
import { Camera, GeoJSONSource, Images, Layer, Map, type CameraOptions, type CameraRef } from '@maplibre/maplibre-react-native';
import { publicViewport, publicBounds, type PublicBounds, type PublicViewport } from '../../data/marketplaceView';
import { useMapStyle, type MapStyle } from '../location/mapStyle';
import { T } from '../Text';
import { Press } from '../Press';
import { V2Action } from './V2Action';
import { sys } from '../system/tokens';
import { useReducedMotion } from '../system/motion';
import type { DiscoveryMapProps } from './DiscoveryMap.types';
import { DISCOVERY_V1_PIN_IMAGES, DiscoveryV1ServerMarkerLayer } from './discovery/DiscoveryV1ServerMarkerLayer';
import { clearBandBounds } from './discovery/mapClearBand';
import { MapCredits, MapSources } from './discovery/MapCredits';
import { traceDiscoveryV1 } from '../../data/discoveryV1Trace';
import { useSyncRef } from '../../hooks/useSyncRef';
import { useCommittedGetter } from '../../hooks/useCommittedGetter';
import { attemptSync } from '../../lib/settle';

type Owner = { key: string; active: boolean; epoch: number; surfaceId: number; ready: boolean; retained: boolean };
type LoadTraceEvent = 'map-mounted' | 'deadline' | 'native-error' | 'map-loaded' | 'frame-fully' | 'retired';
/**
 * Full height of the bottom-anchored selected V17 pin, with a little air: a chosen pin is "seen" only when all of it is
 * clear of the search tools above and of the card or sheet below.
 */
const PIN_TOP_CLEARANCE = 72;
/**
 * The list follows the map (Discovery V47): this long after a move of the person's own has settled, and only if the map
 * then stays still, the visible bounds become the list's area. A pan in several strokes asks once, for where it ended.
 */
export const AREA_SETTLE_MS = 450;
/**
 * A cluster tap or "moja lokacija" moves the camera by the app's hand, so the map reports that move as the app's; it is
 * still the person's intent, and counts as theirs when it settles within this long.
 */
const INTENT_MS = 1_500;
/**
 * A P6 cluster the person opened asked the camera for its members. A slow device reports the settle of that move seconds after the tap,
 * so the settle is taken as the person's own by what it shows (the members' bounds), for this long, not only by the clock above.
 */
const CLUSTER_OPEN_MS = 10_000;
const showsBounds = (view: PublicBounds, wanted: PublicBounds) => {
  const slackX = (view[2] - view[0]) * 0.01, slackY = (view[3] - view[1]) * 0.01;
  return view[0] <= wanted[0] + slackX && view[1] <= wanted[1] + slackY && view[2] >= wanted[2] - slackX && view[3] >= wanted[3] - slackY;
};
/** Native fitBounds can round a viewport slightly; the pin preview has a different center and zoom. */
const restoredCameraReached = (actual: PublicViewport, expected: PublicViewport) => {
  const longitudeSlack = Math.max(0.001, Math.abs(expected.bounds[2] - expected.bounds[0]) * 0.02);
  const latitudeSlack = Math.max(0.001, Math.abs(expected.bounds[3] - expected.bounds[1]) * 0.02);
  return Math.abs(actual.zoom - expected.zoom) <= 0.2
    && Math.abs(actual.center[0] - expected.center[0]) <= longitudeSlack
    && Math.abs(actual.center[1] - expected.center[1]) <= latitudeSlack;
};
const sameViewport = (a: PublicViewport | null, b: PublicViewport) => !!a && a.zoom === b.zoom
  && a.center[0] === b.center[0] && a.center[1] === b.center[1]
  && a.bounds.every((bound, index) => bound === b.bounds[index]);
/** A pill's own press may also reach the map as a tap on empty ground; within this long it is not one. */
const PILL_TAP_MS = 400;
/** A public pin selection opens at neighbourhood scale; this never increases coordinate precision. */
export const NEARBY_ZOOM = 12;
/** Five kilometres each way, fitted inside the usable map; camera framing is not a strict distance filter. */
export const NEARBY_RADIUS_KM = 5;
export function nearbyCameraBounds([lng, lat]: [number, number]): PublicBounds {
  const dy = NEARBY_RADIUS_KM / 111.195;
  const dx = Math.min(180, dy / Math.max(0.01, Math.cos(lat * Math.PI / 180)));
  return [Math.max(-180, lng - dx), Math.max(-85, lat - dy), Math.min(180, lng + dx), Math.min(85, lat + dy)];
}
const sheetZoomOffset = (detent: number | undefined) => detent === 2 ? 0.8 : detent === 1 ? 0.55 : 0;
/** Camera-only regional overview when no public points, saved view or work area is available. Never a location fact or filter. */
const EMPTY_OVERVIEW_BOUNDS: PublicBounds = [18.8, 42.2, 23, 46.2];

/** A single coarse public point still needs neighbourhood context, not a maximum-zoom fit.
 * Camera only: keep server bounds, result scope, saved viewports and marker coordinates untouched. */
function initialCameraBounds(bounds: PublicBounds | null): PublicBounds | null {
  if (!bounds) return null;
  const [west, south, east, north] = bounds;
  // Wrapped bounds describe a wide dateline view, not a tiny local cluster.
  if (west > east) return bounds;
  const span = (low: number, high: number, limit: number): [number, number] => {
    if (high - low >= 0.04) return [low, high];
    const start = Math.max(-limit, Math.min(limit - 0.04, (low + high) / 2 - 0.02));
    return [start, start + 0.04];
  };
  const x = span(west, east, 180), y = span(south, north, 85);
  return [x[0], y[0], x[1], y[1]];
}

/** The native SDK otherwise clips an over-padded fit to about one pixel. Keep a useful window at large text. */
function boundedFitPadding(frame: { width: number; height: number }, toolsBottom: number, fitBottom: number) {
  // The task pin is bottom-anchored: leave its full selected height (64 dp) plus 8 dp clear of the controls above; the map's sources and
  // "moja lokacija" stand above the list at the bottom and are part of `fitBottom`.
  const top = PIN_TOP_CLEARANCE + toolsBottom, bottom = 24 + fitBottom;
  const verticalBudget = Math.max(0, frame.height - Math.min(96, frame.height / 2));
  const verticalScale = Math.min(1, verticalBudget / Math.max(1, top + bottom));
  const side = Math.floor(Math.min(50, Math.max(0, (frame.width - Math.min(96, frame.width / 2)) / 2)));
  return { top: Math.floor(top * verticalScale), right: side, bottom: Math.floor(bottom * verticalScale), left: side };
}

/** MapLibre owns the camera; P6 supplies the bounded public marker geometry and clustering. */
function MapSession(props: DiscoveryMapProps & { owns: () => boolean; onRetry: () => void; mapStyle: MapStyle; onLoadStatus: (status: 'loading' | 'ready' | 'failed') => void }) {
  const reduced = useReducedMotion(), camera = useRef<CameraRef>(null);
  // The native camera may attach after the map reports ready. A pending one-shot fit must be retried when it does.
  const [cameraReady, setCameraReady] = useState(false);
  const attachCamera = useCallback((value: CameraRef | null) => {
    camera.current = value;
    if (value) setCameraReady(true);
    else setCameraReady(false);
  }, []);
  const [status, setStatus] = useState<'loading' | 'ready' | 'failed'>('loading');
  const [listDetent, setListDetent] = useState<number | undefined>(undefined);
  const failure = useRef<'deadline' | 'native-error' | null>(null);
  const workAreaMayApply = useRef(!props.viewport);
  const traceStart = useRef<number | null>(null), traced = useRef(new Set<LoadTraceEvent>());
  const traceLoad = useCallback((event: LoadTraceEvent) => {
    // Next DEV checkpoint only: six fixed events at most, elapsed time and no map/user/request data.
    if (Constants.expoConfig?.android?.package !== 'rs.uskoci.dev' || traced.current.has(event)) return;
    if (traceStart.current === null) traceStart.current = Date.now();
    traced.current.add(event);
    console.info(`[USKOCI_MAP_LOAD] ${JSON.stringify([event, Math.max(0, Math.round(Date.now() - traceStart.current))])}`);
  }, []);
  const [nativeFrameReady, setNativeFrameReady] = useState(false), focused = useRef(true);
  const [focusEpoch, setFocusEpoch] = useState(0);
  // A pin preview can keep the native map alive under task details. Its camera is temporary even if the
  // server clears the selected key while the route is away; restore the person's saved area on return.
  const previewCameraActive = useRef(false);
  const previewReturnViewport = useRef<PublicViewport | null>(null);
  const previewReturnBounds = useRef<PublicBounds | null>(null);
  // Native settles for the old pin flight may arrive after the card has closed or another
  // destination was chosen. Until that destination is reached, they own no browse state.
  const previewRestore = useRef<PublicViewport | null>(null);
  const pendingCameraBounds = useRef<PublicBounds | null>(null);
  const retirePreviewReturn = (destination: PublicBounds) => {
    previewCameraActive.current = false;
    previewReturnViewport.current = null;
    previewReturnBounds.current = null;
    previewRestore.current = null;
    // A previous camera flight can still settle after this fit was dispatched,
    // even if no pin preview was open. Ignore it until native reaches this destination.
    pendingCameraBounds.current = destination;
  };
  // The settled native camera is only read when the sheet changes detent. Keep it out of
  // React state so repeated native settle events do not redraw the map and its pin layers.
  const viewport = useRef(props.viewport);
  // Discovery V47: there is no "Pretražite ovu oblast" any more. A move of the person's own settles, the map waits
  // `AREA_SETTLE_MS`, and the list follows the bounds; a new move of theirs before that starts the wait again.
  const areaTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const cancelArea = useCallback(() => { if (areaTimer.current) { clearTimeout(areaTimer.current); areaTimer.current = null; } }, []);
  /** When the person last asked the camera to move by a tap (a cluster, "moja lokacija"); 0 when nothing is asked. */
  const intent = useRef(0);
  /** The members' bounds a tapped P6 cluster asked the camera to show, and when (see CLUSTER_OPEN_MS). */
  const openedCluster = useRef<{ bounds: PublicBounds; at: number } | null>(null);
  const pendingServerFocus = useRef<{ key: string } | null>(null);
  /** The first fit covers the server buckets already read; only its own native settle may skip another MAP read. */
  const skipSettledRefresh = useRef(false);
  /** MapLibre can repeat an unchanged settle after a pin or price layer update. */
  const lastReadyViewport = useRef<PublicViewport | null>(null);
  const sheetCamera = useRef<{ detent: number | undefined; baseZoom: number | null; center: [number, number] | null }>(
    { detent: listDetent, baseZoom: null, center: null });
  const resetSheetCamera = () => { sheetCamera.current = { detent: listDetent, baseZoom: null, center: null }; };
  const manualMapIntent = () => {
    if (!owns()) return;
    // A new touch supersedes a pan's pending area read even when the same pin is
    // already selected and the screen therefore does not render a new choice.
    cancelArea();
    skipSettledRefresh.current = false;
    workAreaMayApply.current = false;
    resetSheetCamera();
    latest.current.props.onUserIntent?.();
    pendingServerFocus.current = null;
  };
  const settledZoom = useRef(props.viewport?.zoom ?? null);
  const fitted = useRef<number | null>(null), centeredNearby = useRef<number | null>(null);
  /** When a pill was last pressed, so that the same touch is not also taken as a tap on the empty map. */
  const pillTap = useRef(0);
  const [frame, setFrame] = useState<{ width: number; height: number } | null>(null);
  const frameNow = useRef(frame); useSyncRef(frameNow, frame);
  const [sourcesOpen, setSourcesOpen] = useState(false);
  useFocusEffect(useCallback(() => {
    focused.current = true; setNativeFrameReady(false); setFocusEpoch(epoch => epoch + 1);
    return () => {
      focused.current = false; traceLoad('retired');
      cancelArea(); intent.current = 0; openedCluster.current = null;
      pendingServerFocus.current = null;
      // The same reset as `resetSheetCamera` with the detent this callback has always closed over: the first
      // render's `undefined`, so the next settled detent after a return re-bases instead of moving the camera.
      sheetCamera.current = { detent: undefined, baseZoom: null, center: null }; setSourcesOpen(false);
    };
  }, [traceLoad, cancelArea, setSourcesOpen]));
  const mounted = useRef(true), load = useRef(status);
  const serverMap = props.p6Server;
  // P6 MAP buckets already own clustering. Geometry ownership intentionally excludes selectedKey/callbacks:
  // selecting a bucket must not remount the native map or lose its viewport.
  const dataKey = useMemo(() => JSON.stringify(serverMap.markers.map(marker => marker.kind === 'TASK'
      ? [marker.kind, marker.key, marker.point, marker.taskId]
      : marker.kind === 'PLACE' ? [marker.kind, marker.key, marker.point, marker.taskCount]
        : [marker.kind, marker.key, marker.point, marker.taskCount, marker.distinctPointCount, marker.memberBounds])
      .sort((a, b) => String(a[1]).localeCompare(String(b[1])))), [serverMap.markers]);
  const latest = useRef({ props, dataKey }); useSyncRef(latest, { props, dataKey });
  const owns = () => mounted.current && props.owns() && latest.current.dataKey === dataKey;
  const receiveDetent = useCallback((value: number | undefined) => {
    if (mounted.current && props.owns()) setListDetent(value);
  // eslint-disable-next-line react-hooks/exhaustive-deps -- reads the latest values at run time; re-runs only on the listed fields
  }, [props.owns]);
  const detentSignal = props.listDetent;
  useAnimatedReaction(() => detentSignal?.value, (value, prior) => {
    if (value !== prior) runOnJS(receiveDetent)(value);
  }, [detentSignal, receiveDetent]);
  /**
   * The part of `bounds` the person can see right now: below the floating search tools and above the list sheet or a chosen pin's card. The list
   * follows this band (a task under the sheet is not one they looked at); the server buckets keep the whole view.
   */
  const seenBounds = (bounds: PublicBounds) => {
    const now = latest.current.props, height = frameNow.current?.height ?? 0;
    const bottom = Math.min(now.sheetTop ? now.sheetTop.value : height, height - Math.max(0, now.coverBottom ?? 0));
    return clearBandBounds(bounds, height, now.toolsBottom ?? 0, bottom);
  };
  // Restore the actual visible bounds. Native camera `center` is the padded target after a pin/fit move; restoring
  // that target without its old padding moves the visible geography behind the sheet. Bounds already include that
  // offset, and need no new fit to the task dataset. This constructor runs only when this map session mounts.
  // A new map gets only an unoccluded provisional bounds view: the screen's
  // first render still holds whole-window sheet estimates, so those must never be frozen into the native camera.
  const serverInitialBounds = initialCameraBounds(serverMap.wholeBounds);
  const initialFitPending = useRef(!props.viewport);
  const [initial] = useState(() => props.viewport ? { bounds: props.viewport.bounds, padding: { top: 0, right: 0, bottom: 0, left: 0 } }
    : { bounds: serverInitialBounds ?? EMPTY_OVERVIEW_BOUNDS,
      padding: { top: 24, right: 50, bottom: 24, left: 50 } });
  // A pin may be touched before the first native settle has supplied a viewport.
  // Keep the last deliberate browse destination so closing that early preview can still return to the map.
  const browseBounds = useRef<PublicBounds>(initial.bounds);
  useEffect(() => {
    mounted.current = true;
    props.onLoadStatus('loading');
    traceLoad('map-mounted');
    const timer = setTimeout(() => { if (mounted.current && props.owns() && load.current === 'loading') { traceLoad('deadline'); failure.current = 'deadline'; load.current = 'failed'; props.onLoadStatus('failed'); setStatus('failed'); } }, 15_000);
    return () => { traceLoad('retired'); mounted.current = false; clearTimeout(timer); cancelArea(); };
  // eslint-disable-next-line react-hooks/exhaustive-deps -- reads the latest values at run time; re-runs only on the listed fields
  }, []);
  const mark = (value: 'ready' | 'failed') => {
    if (!mounted.current || (value === 'ready' && !owns())) return;
    // The display deadline offers recovery without retiring this native map. Only its actual load success may
    // dismiss that notice; an explicit native error stays terminal and retired owners cannot recover another map.
    if (value === 'ready' && load.current === 'failed' && failure.current !== 'deadline') return;
    failure.current = value === 'failed' ? 'native-error' : null;
    load.current = value; props.onLoadStatus(value); setStatus(value);
  };
  const moveCamera = (options: { center: [number, number] } & CameraOptions, duration: number): boolean => {
    const nativeCamera = camera.current;
    if (!nativeCamera) return false;
    previewRestore.current = null;
    pendingCameraBounds.current = null;
    // Only the first fit's own settle can skip MAP. Its native event may arrive after a newer camera destination.
    skipSettledRefresh.current = false;
    if (reduced) nativeCamera.jumpTo(options); else nativeCamera.easeTo({ ...options, duration });
    return true;
  };
  // There are no zoom buttons: the map is zoomed with two fingers (or a double tap), as the map apps people know are (the owner, 8 Oct 2026).
  /**
   * A P6 cluster opens the way a native one does: the camera goes into it, and the list and the map follow where it lands, because
   * opening it is the person's own move. The tap itself reads nothing: the settled region does (`onArea`), over what is then visible.
   */
  const openServerCluster = (memberBounds: PublicBounds) => {
    if (!frame || !camera.current) return;
    // A cluster tap replaces the pin preview with a deliberate browse destination.
    // Its selection clears in the next render; that must not launch the old return flight.
    retirePreviewReturn(memberBounds);
    browseBounds.current = memberBounds;
    initialFitPending.current = false;
    intent.current = Date.now();
    openedCluster.current = { bounds: memberBounds, at: Date.now() };
    camera.current.fitBounds(memberBounds, { padding: boundedFitPadding(frame, props.toolsBottom ?? 0, props.fitBottom ?? 56),
      duration: reduced ? 0 : sys.motion.camera });
  };
  // The list sheet and map furniture redraw often; unchanged native buckets must not redraw with them.
  // Keep the layer's callback stable, while its action always uses the latest committed map owner and screen handler.
  const serverMarkerPress = useRef<DiscoveryMapProps['p6Server']['onSelect']>(() => {});
  useSyncRef(serverMarkerPress, marker => {
    if (!owns() || load.current !== 'ready') return;
    pillTap.current = Date.now(); manualMapIntent();
    if (marker.kind === 'CLUSTER') openServerCluster(marker.memberBounds);
    latest.current.props.p6Server.onSelect(marker);
  });
  const pressServerMarker = useCallback<DiscoveryMapProps['p6Server']['onSelect']>(
    marker => serverMarkerPress.current(marker), []);
  // A new TASK or PLACE choice centers its public point once, at neighbourhood scale or the person's closer zoom.
  // A saved choice on return stays put; later card measurements or bucket reads cannot replay the flight.
  const serverKey = serverMap.selectedKey;
  const serverChoice = useRef<string | null>(serverKey);
  const initialServerMarker = serverMap.selectedMarker?.key === serverKey ? serverMap.selectedMarker
    : serverMap.markers.find(candidate => candidate.key === serverKey) ?? null;
  const serverChoicePoint = useRef(initialServerMarker?.point ?? null);
  useEffect(() => {
    const key = serverMap.selectedKey;
    const marker = serverMap.selectedMarker?.key === key ? serverMap.selectedMarker
      : serverMap.markers.find(candidate => candidate.key === key) ?? null;
    const pointChanged = !!key && !!marker && (marker.point.lat !== serverChoicePoint.current?.lat
      || marker.point.lng !== serverChoicePoint.current?.lng);
    if (key !== serverChoice.current || pointChanged) {
      serverChoice.current = key; serverChoicePoint.current = marker?.point ?? null;
      pendingServerFocus.current = null; resetSheetCamera();
      if (key && marker && marker.kind !== 'CLUSTER') pendingServerFocus.current = { key };
    }
    const request = pendingServerFocus.current;
    if (!request) return;
    if (!owns() || key !== request.key || !marker || marker.kind === 'CLUSTER' || (props.fitTo && props.fitTo.key !== fitted.current)
      || (props.centerNearby && props.centerNearby.key !== centeredNearby.current)) { pendingServerFocus.current = null; return; }
    if (status !== 'ready' || !frame || props.cameraLayoutReady === false || !camera.current) return;
    pendingServerFocus.current = null; initialFitPending.current = false;
    cancelArea(); intent.current = 0; openedCluster.current = null;
    const returnViewport = viewport.current ?? props.viewport;
    const dispatched = moveCamera({ center: [marker.point.lng, marker.point.lat], zoom: Math.min(18, Math.max(NEARBY_ZOOM, settledZoom.current ?? NEARBY_ZOOM)),
      padding: boundedFitPadding(frame, props.toolsBottom ?? 0, props.coverBottom || props.focusBottom || 0) }, sys.motion.camera);
    if (dispatched) {
      if (!previewCameraActive.current) {
        previewReturnViewport.current = returnViewport;
        previewReturnBounds.current = browseBounds.current;
      }
      previewCameraActive.current = true;
    }
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [serverMap.selectedKey, serverMap.selectedMarker?.point.lat, serverMap.selectedMarker?.point.lng,
    props.coverBottom, props.focusBottom, status, frame, props.cameraLayoutReady, props.toolsBottom,
    dataKey, props.fitTo?.key, props.centerNearby?.key]);
  useEffect(() => {
    const returnViewport = previewReturnViewport.current ?? props.viewport;
    const returnBounds = returnViewport?.bounds ?? previewReturnBounds.current;
    if (!previewCameraActive.current || serverMap.selectedKey
      || (props.fitTo && fitted.current !== props.fitTo.key)
      || (props.centerNearby && centeredNearby.current !== props.centerNearby.key)
      || !returnBounds || status !== 'ready' || props.cameraLayoutReady === false || !frame || !owns() || !camera.current) return;
    previewCameraActive.current = false;
    previewReturnViewport.current = null;
    previewReturnBounds.current = null;
    previewRestore.current = returnViewport;
    pendingCameraBounds.current = returnViewport ? null : returnBounds;
    if (returnViewport) {
      viewport.current = returnViewport;
      settledZoom.current = returnViewport.zoom;
    }
    cancelArea(); intent.current = 0; openedCluster.current = null;
    skipSettledRefresh.current = false;
    camera.current.fitBounds(returnBounds, { padding: { top: 0, right: 0, bottom: 0, left: 0 }, duration: reduced ? 0 : sys.motion.camera });
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [serverMap.selectedKey, props.viewport, status, props.cameraLayoutReady, frame, focusEpoch]);
  // Settled detents produce one quiet camera move, never a frame-by-frame bridge call. The same base is used for both
  // directions, so repeated opening/closing cannot accumulate zoom or center drift. A new map gesture/destination wins.
  useEffect(() => {
    const previous = sheetCamera.current, detent = listDetent;
    if (previous.detent === detent) return;
    sheetCamera.current = { ...previous, detent };
    const settledViewport = viewport.current;
    if (detent === undefined || previous.detent === undefined || status !== 'ready' || !owns() || !settledViewport || !frame
      || props.cameraLayoutReady === false || initialFitPending.current || serverMap.selectedKey
      || props.fitTo || props.centerNearby || areaTimer.current !== null || (openedCluster.current && Date.now() - openedCluster.current.at <= CLUSTER_OPEN_MS)
      || pendingServerFocus.current) { resetSheetCamera(); return; }
    const baseZoom = previous.baseZoom ?? Math.min(18, (settledZoom.current ?? settledViewport.zoom) + sheetZoomOffset(previous.detent));
    const center = previous.center ?? settledViewport.center;
    sheetCamera.current = { detent, baseZoom, center };
    cancelArea(); intent.current = 0; openedCluster.current = null;
    moveCamera({ center, zoom: Math.max(0, baseZoom - sheetZoomOffset(detent)), padding: { top: 0, right: 0, bottom: 0, left: 0 } }, sys.motion.camera);
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [listDetent]);
  // Exactly one first fit after BOTH native frame and screen overlays are measured. It is not a live camera binding:
  // changing rows, sheet height, tools or font size later cannot take the map away from the person's chosen view.
  useEffect(() => {
    if (!initialFitPending.current || status !== 'ready' || !owns()) return;
    if (props.initialWorkArea && workAreaMayApply.current) return;
    // A deliberate camera destination always wins, even if it is still waiting for the layout below.
    if (props.fitTo || props.centerNearby) { initialFitPending.current = false; return; }
    if (!frame || props.cameraLayoutReady === false || !camera.current) return;
    const resultBounds = initialCameraBounds(serverMap.wholeBounds);
    const bounds = resultBounds ?? EMPTY_OVERVIEW_BOUNDS;
    browseBounds.current = bounds;
    initialFitPending.current = false;
    cancelArea(); intent.current = 0; openedCluster.current = null;
    if (resultBounds) skipSettledRefresh.current = true;
    camera.current.fitBounds(bounds, { padding: boundedFitPadding(frame, props.toolsBottom ?? 0, props.fitBottom ?? 56), duration: 0 });
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [status, frame, props.cameraLayoutReady, props.toolsBottom, props.fitBottom, dataKey, props.fitTo?.key, props.centerNearby?.key, props.initialWorkArea?.key, serverMap.wholeBounds]);
  // The route owns this optional first-camera lifetime; fields and public GeoJSON never change.
  // Remembered viewport, selected pin, search, Nearby and manual gestures win.
  useEffect(() => {
    if (!owns() || !workAreaMayApply.current) return;
    if (serverMap.selectedKey || props.fitTo || props.centerNearby) {
      workAreaMayApply.current = false; return;
    }
    const request = props.initialWorkArea;
    if (!request || status !== 'ready' || !frame || props.cameraLayoutReady === false || !camera.current) return;
    const bounds = publicBounds(request.bounds);
    workAreaMayApply.current = false;
    if (bounds && bounds[0] <= bounds[2]) {
      browseBounds.current = bounds;
      cancelArea(); intent.current = 0; openedCluster.current = null;
      skipSettledRefresh.current = false;
      // An optional failure leaves the existing initial-fit/retry path intact.
      const padding = boundedFitPadding(frame, props.toolsBottom ?? 0, props.fitBottom ?? 56), nativeCamera = camera.current;
      if (attemptSync(() => nativeCamera.fitBounds(bounds, { padding, duration: 0 }))) initialFitPending.current = false;
    }
    props.onInitialWorkAreaHandled?.(request.key);
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [props.initialWorkArea, status, frame, props.cameraLayoutReady, props.toolsBottom, props.fitBottom,
    serverMap.selectedKey, props.fitTo, props.centerNearby]);
  // A place chosen in the search: the camera brings its pins into view once, as its own move (never an area).
  useEffect(() => {
    const request = props.fitTo;
    if (!request || fitted.current === request.key || !owns()) return;
    // The new destination owns the camera even while its sheet layout is still being measured.
    if (status !== 'ready' || !frame || props.cameraLayoutReady === false || !cameraReady || !camera.current) return;
    const dispatched = attemptSync(() => camera.current!.fitBounds(request.bounds, {
      padding: boundedFitPadding(frame, props.toolsBottom ?? 0, request.bottom), duration: reduced ? 0 : sys.motion.camera,
    }));
    if (!dispatched) return;
    retirePreviewReturn(request.bounds);
    initialFitPending.current = false; pendingServerFocus.current = null;
    fitted.current = request.key;
    resetSheetCamera();
    cancelArea();
    intent.current = 0; openedCluster.current = null;
    skipSettledRefresh.current = false;
    browseBounds.current = request.bounds;
    props.onFitted?.(request.key);
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [props.fitTo?.key, status, props.cameraLayoutReady, frame, cameraReady]);
  // "Moja lokacija": one explicit location capture fits five kilometres each way around the person,
  // with the person in the middle of the map that is left clear between the tools above and the list below. It is never a pin or a stored place.
  // The move is the person's own (they asked for it), so the list follows where it settles and shows the tasks around them (`onArea`), as it does
  // after a drag or a cluster. The dot that shows where they are is drawn by the screen's own layer (`me`), only for as long as this visit lasts.
  useEffect(() => {
    const target = props.centerNearby;
    if (!target || target.key === centeredNearby.current || !owns()) return;
    if (target.center.length !== 2 || !target.center.every(Number.isFinite) || Math.abs(target.center[0]) > 180 || Math.abs(target.center[1]) > 90) return;
    if (status !== 'ready' || !camera.current || !frame || props.cameraLayoutReady === false) return;
    initialFitPending.current = false; pendingServerFocus.current = null;
    centeredNearby.current = target.key;
    resetSheetCamera();
    cancelArea(); intent.current = 0; openedCluster.current = null;
    skipSettledRefresh.current = false;
    const bounds = nearbyCameraBounds(target.center);
    retirePreviewReturn(bounds);
    browseBounds.current = bounds;
    camera.current.fitBounds(bounds, { padding: boundedFitPadding(frame, props.toolsBottom ?? 0, props.nearbyFitBottom ?? props.fitBottom ?? 56), duration: reduced ? 0 : sys.motion.camera });
    intent.current = Date.now();
    openedCluster.current = { bounds, at: Date.now() };
    props.onNearbyConsumed?.(target.key);
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [props.centerNearby, status, frame, props.cameraLayoutReady, props.toolsBottom, props.nearbyFitBottom, props.fitBottom]);
  // The map's furniture (UX plan section P; the owner's phone of 8 Oct 2026): the map's sources stand at the bottom left, in the one row
  // directly ABOVE the list sheet that "moja lokacija" (drawn by the screen) ends on the right, and the row moves with the sheet. A pin's
  // card that lies over the map's bottom lifts the row above the card; when the list is all the way up no map is left and the row fades.
  // All of it is arithmetic on the UI thread (`mapControls`), none of it springs.
  const sheetTop = props.sheetTop, locked = !!props.locked;
  // Where the person is, for as long as this visit lasts: one point, never a track (see `useNearbyMap`). A native layer, as the markers are.
  const meLng = props.me?.[0], meLat = props.me?.[1];
  const meSource = useMemo(() => meLng !== undefined && meLat !== undefined
    ? JSON.stringify({ type: 'Feature', properties: {}, geometry: { type: 'Point', coordinates: [meLng, meLat] } }) : null, [meLng, meLat]);
  return <View style={s.container} onLayout={event => { const { width, height: tall } = event.nativeEvent.layout; if (width > 0 && tall > 0) setFrame(current => current?.width === width && current.height === tall ? current : { width, height: tall }); }}>
    {/* With the list at its full height the map is a strip: it takes no gesture and a screen reader skips it (the strip below asks for the half height). */}
    <View testID="discovery-map-box" style={s.mapBox} pointerEvents={locked ? 'none' : 'auto'} accessibilityElementsHidden={locked}
      importantForAccessibility={locked ? 'no-hide-descendants' : 'auto'}>
    {/* Use the supported texture renderer: SurfaceView.onWindowResize caused a confirmed Android ANR. */}
    <Map style={s.map} mapStyle={props.mapStyle} androidView="texture" logo={false}
      attribution={false} tintColor={sys.color.muted}
      touchPitch={false} touchRotate={false} accessibilityLabel="Mapa približnih lokacija zadatka"
      onDidFinishLoadingMap={() => { if (owns()) traceLoad('map-loaded'); mark('ready'); }}
      onDidFailLoadingMap={() => { if (owns()) traceLoad('native-error'); mark('failed'); }}
      // One real native frame per focus entry, not a timer or per-frame state updates. Map readiness alone
      // may survive a detached route while its annotation bitmap is stale. Stop listening as soon as it returns.
      onDidFinishRenderingFrameFully={nativeFrameReady ? undefined : () => { if (focused.current && owns()) { traceLoad('frame-fully'); setNativeFrameReady(true); } }}
      // A tap on the map where there is no pin closes an open pin's card. A pin's press stops at its source, and a price
      // pill's own press is not taken as a tap on the ground under it.
      onPress={() => { if (owns() && load.current === 'ready' && Date.now() - pillTap.current > PILL_TAP_MS) {
        manualMapIntent(); latest.current.props.p6Server.onClear?.();
      } }}
      // The person takes hold of the map again before the last move's wait is over: that move was not where they stopped.
      onRegionWillChange={event => { if (owns() && event.nativeEvent?.userInteraction === true) { initialFitPending.current = false; previewCameraActive.current = false; previewReturnViewport.current = null; previewReturnBounds.current = null; previewRestore.current = null; pendingCameraBounds.current = null; openedCluster.current = null; manualMapIntent(); } }}
      // The region the camera settles into on first load arrives BEFORE the map reports itself
      // ready, so this guard used to throw it away — and nothing else produces a viewport. The viewport
      // is known as soon as the map says where it is; persisting that position upward still waits for ready,
      // so a neutral world overview never becomes the remembered viewport, nor the list's area.
      onRegionDidChange={event => { if (!owns()) return; const value = publicViewport(event.nativeEvent);
        const userMove = event.nativeEvent?.userInteraction === true;
        const restoring = previewRestore.current, restoringBounds = pendingCameraBounds.current;
        if ((restoring || restoringBounds) && !userMove) {
          // FitBounds reports the restored region after the previous pin flight's
          // late settle. Ignore only that obsolete settle, not a real hand move.
          if (!value || (restoring ? !restoredCameraReached(value, restoring) : !showsBounds(value.bounds, restoringBounds!))) return;
          previewRestore.current = null; pendingCameraBounds.current = null;
        } else if (userMove) { previewRestore.current = null; pendingCameraBounds.current = null; }
        const opened = openedCluster.current;
        // A native settle from the camera we just left may arrive after a cluster/Nearby fit was dispatched.
        // Its old bounds are not the person's requested destination and must not start a PAGE/MAP traversal.
        if (opened && !userMove && Date.now() - opened.at <= CLUSTER_OPEN_MS
          && (!value || !showsBounds(value.bounds, opened.bounds))) return;
        viewport.current = value;
        if (value) settledZoom.current = value.zoom;
        if (userMove) { initialFitPending.current = false; previewCameraActive.current = false; previewReturnViewport.current = null; previewReturnBounds.current = null; manualMapIntent(); }
        if (value && load.current === 'ready' && !initialFitPending.current) {
          // A layer refresh can emit another settle with exactly the same camera. Neither the route nor either
          // pin reader has new geometry to consume. A real gesture still runs, even if it ends at the same view.
          if (!userMove && sameViewport(lastReadyViewport.current, value)) return;
          lastReadyViewport.current = { ...value, center: [...value.center] as [number, number], bounds: [...value.bounds] as PublicBounds };
          // A pin's quiet focus is temporary preview geometry. Persisting it made Back from details reopen
          // the map at the pin's artificial zoom instead of the person's previous area. A hand-driven move
          // still becomes the new remembered viewport, even while a preview is open.
          const previewFocus = !!(previewCameraActive.current || serverMap.selectedKey || pendingServerFocus.current);
          if (!previewFocus || userMove) browseBounds.current = value.bounds;
          if (!previewFocus || event.nativeEvent?.userInteraction === true) latest.current.props.onViewport(value);
          // Only the person's own move makes the list follow the map: a drag or a pinch (the map says so), or a cluster or "moja
          // lokacija" they tapped. The camera's own moves (the first fit, a chosen pin, a chosen place) never.
          const showsOpened = !!opened && Date.now() - opened.at <= CLUSTER_OPEN_MS && showsBounds(value.bounds, opened.bounds);
          const own = event.nativeEvent?.userInteraction === true || (intent.current > 0 && Date.now() - intent.current <= INTENT_MS) || showsOpened;
          intent.current = 0;
          if (showsOpened || (opened && Date.now() - opened.at > CLUSTER_OPEN_MS)) openedCluster.current = null;
          traceDiscoveryV1('settled', showsOpened ? 'OWN_CLUSTER' : own ? 'OWN_MOVE' : 'QUIET_MOVE');
          if (own) {
            cancelArea();
            const bounds = value.bounds;
            const areaIntentVersion = latest.current.props.areaIntentVersion?.current;
            areaTimer.current = setTimeout(() => {
              areaTimer.current = null;
              if (mounted.current && props.owns() && load.current === 'ready'
                && latest.current.props.areaIntentVersion?.current === areaIntentVersion) latest.current.props.onArea(seenBounds(bounds), bounds);
            }, AREA_SETTLE_MS);
          } else {
            // A camera move that is not the person's own (a fit, a chosen place, Nearby, a saved work area, a restored view): the list
            // stays, but the server buckets must cover what is now on screen.
            if (skipSettledRefresh.current) skipSettledRefresh.current = false;
            else latest.current.props.p6Server.onViewportSettled?.(value.bounds);
          }
        }
      }}>
      <Camera ref={attachCamera} initialViewState={initial} minZoom={0} maxZoom={18} />
      <Images images={DISCOVERY_V1_PIN_IMAGES} />
      {/* The person's own dot (after "moja lokacija"): under the pins, so a pin is always the thing that can be touched. */}
      {meSource ? <GeoJSONSource id="me" data={meSource}>
        <Layer id="me-dot" type="symbol" layout={{ 'icon-image': 'v17-location', 'icon-size': 42 / 96, 'icon-anchor': 'center',
          'icon-allow-overlap': true, 'icon-ignore-placement': true }} />
      </GeoJSONSource> : null}
      {/* The server buckets are native layers, not view annotations: a bitmap of a React view needs its child laid out inside MapLibre's
          offscreen container, and none was ever drawn on the emulator (queued annotations lost their size, later ones snapshot blank). */}
      <DiscoveryV1ServerMarkerLayer markers={serverMap.markers} selectedKey={serverMap.selectedKey}
        selectedMarker={serverMap.selectedMarker} selectedTask={serverMap.selectedTask}
        items={props.items}
        onSelect={pressServerMarker} />
    </Map>
    </View>
    {locked ? <Press testID="discovery-map-strip" accessibilityRole="button" accessibilityLabel="Prikažite više mape" accessibilityHint="Spušta listu do pola." scaleTo={1} onPress={() => { if (owns()) props.onStripPress?.(); }} style={StyleSheet.absoluteFill} /> : null}
    <MapCredits bottom={props.creditsBottom} covered={props.creditsCovered || locked}
      locate={!!props.locateShown} onPress={() => { if (owns()) setSourcesOpen(true); }} />
    {sourcesOpen ? <MapSources reduced={reduced} onClose={() => setSourcesOpen(false)} /> : null}
    {status !== 'ready' ? <View style={[s.feedback, { paddingTop: (props.toolsBottom ?? 0) + 24, paddingBottom: (props.focusBottom ?? 0) + 24 }]}>
      {status === 'loading' ? <><ActivityIndicator color={sys.color.green} /></>
        : <><T variant="title" accessibilityRole="alert">Mapa nije učitana</T><T variant="body">Proverite vezu. Zadaci i filteri ostaju u listi.</T>
          <V2Action label="Pokušajte ponovo sa mapom" onPress={() => { if (owns()) props.onRetry(); }} />
          {/* A screen whose list is a sheet over the map already offers the list on the sheet's own top line. */}
          {sheetTop ? null : <V2Action label="Pogledajte listu" onPress={props.onList} />}</>}</View> : null}
  </View>;
}
export function DiscoveryMap(props: DiscoveryMapProps) {
  // WI-40: this wrapper stays outside the compiler on purpose. Leaving the screen must not re-render it: the native
  // map stays under a pushed screen until a later render decides from the blur-time owner lease. Mutating the lease
  // on blur does not trigger a render that would show the placeholder during the push animation. It chooses the
  // compiled MapSession's key and surface identity.
  const [owner, setOwner] = useState<Owner | null>(null), [attempt, setAttempt] = useState(0);
  const current = useRef<Owner | null>(null), epoch = useRef(0), latestKey = useRef(props.scopeKey); useSyncRef(latestKey, props.scopeKey);
  const surface = useRef(0);
  const latestRetention = useRef(props.canRetainMap); useSyncRef(latestRetention, props.canRetainMap);
  const getOwner = useCommittedGetter(owner);
  // Place names in Serbian Latin: the map mounts once its style is known (read once for the whole app).
  const mapStyle = useMapStyle();
  useFocusEffect(useCallback(() => {
    const prior = getOwner();
    const reuse = !!prior?.retained && prior.ready && latestKey.current === props.scopeKey;
    if (!reuse) surface.current++;
    const scope: Owner = { active: true, key: props.scopeKey, epoch: ++epoch.current,
      surfaceId: surface.current, ready: reuse, retained: false };
    current.current = scope; setOwner(scope);
    return () => {
      // This scope stays dead forever. A new focus gets fresh callback closures even when the native view survives.
      scope.active = false;
      if (current.current === scope) {
        current.current = null;
        scope.retained = scope.ready && latestKey.current === scope.key && latestRetention.current?.() === true;
      }
    };
  }, [props.scopeKey, getOwner]));
  const active = !!owner?.active && owner.key === props.scopeKey;
  if (!owner || owner.key !== props.scopeKey || (!active && !owner.retained))
    return <View style={s.feedback}><T>Mapa je dostupna dok je ovaj pregled otvoren.</T></View>;
  if (!mapStyle) return <View style={[s.feedback, { paddingTop: (props.toolsBottom ?? 0) + 24 }]}><ActivityIndicator color={sys.color.green} /></View>;
  const owns = () => current.current === owner && owner.active && latestKey.current === owner.key;
  const surfaceId = owner.surfaceId;
  return <MapSession key={`${surfaceId}:${attempt}`} {...props} mapStyle={mapStyle} owns={owns}
    onLoadStatus={status => {
      const scope = current.current;
      if (scope && surface.current === surfaceId && scope.surfaceId === surfaceId && latestKey.current === scope.key)
        scope.ready = status === 'ready';
    }}
    onRetry={() => { if (owns()) { const scope = current.current; if (scope) scope.ready = false; setAttempt(value => value + 1); } }} />;
}
const s = StyleSheet.create({ container: { flex: 1, minHeight: 180, backgroundColor: sys.color.greenSoft }, mapBox: { flex: 1 }, map: { flex: 1 },
  feedback: { ...StyleSheet.absoluteFill, padding: 24, gap: 16, justifyContent: 'center', backgroundColor: sys.color.surface },
});
