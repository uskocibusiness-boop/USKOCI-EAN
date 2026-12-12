import type { ImageSourcePropType } from 'react-native';

/** Only artwork selected by an active screen belongs in the mobile bundle. */
export type MapPinId = 'map-task-selected' | 'map-route-start' | 'map-route-end';

export type MapPinSpec = {
  id: MapPinId;
  label: string;
  source: ImageSourcePropType;
  anchor: { x: number; y: number };
  widthDp: number;
  heightDp: number;
};

export const MAP_PIN_SPECS: Record<MapPinId, MapPinSpec> = {
  'map-task-selected': {
    id: 'map-task-selected',
    label: 'Pin — izabran zadatak',
    source: require('../../../assets/v3/maps/map-task-selected.png'),
    anchor: { x: 0.486613, y: 0.988636 },
    widthDp: 36,
    heightDp: 47.25,
  },
  'map-route-start': {
    id: 'map-route-start',
    label: 'Pin — polazište (A)',
    source: require('../../../assets/v3/maps/map-route-start.png'),
    anchor: { x: 0.481633, y: 0.987667 },
    widthDp: 36,
    heightDp: 47.81,
  },
  'map-route-end': {
    id: 'map-route-end',
    label: 'Pin — odredište (B)',
    source: require('../../../assets/v3/maps/map-route-end.png'),
    anchor: { x: 0.4827, y: 0.987667 },
    widthDp: 36,
    heightDp: 47.25,
  },
};

export const ROBOT_ASSETS = {
  needWelcome: require('../../../assets/v3/robots/robot-need-welcome.png'),
  canWelcome: require('../../../assets/v3/robots/robot-can-welcome.png'),
  needNoResults: require('../../../assets/v3/robots/robot-need-no-results.png'),
  needWriting: require('../../../assets/v3/robots/robot-need-writing.png'),
  canReady: require('../../../assets/v3/robots/robot-can-ready.png'),
  duoMessage: require('../../../assets/v3/robots/robot-duo-message.png'),
} as const;

export const ILLUSTRATION_ASSETS = {
  emptyMessages: require('../../../assets/v3/illustrations/illustration-empty-messages.png'),
  waitingReply: require('../../../assets/v3/illustrations/illustration-waiting-reply.png'),
} as const;
