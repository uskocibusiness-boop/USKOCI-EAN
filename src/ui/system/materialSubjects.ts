/**
 * Original bundled subjects, shared by every normal decorative fact.
 * Small marks, explicit status tones and disabled states keep the vector renderer.
 * These static images never assert a confirmation, price, count or availability.
 */
export const MATERIAL_SUBJECTS: Partial<Record<string, number>> = {
  home: require('../../../assets/illustrations/natural-v1/home.webp'),
  pin: require('../../../assets/discovery/v17/task.png'),
  calendar: require('../../../assets/illustrations/natural-v1/calendar.webp'),
  clock: require('../../../assets/illustrations/natural-v1/clock.webp'),
  users: require('../../../assets/illustrations/v17/people.webp'),
  money: require('../../../assets/illustrations/natural-v1/money.webp'),
  map: require('../../../assets/illustrations/natural-v1/map.webp'),
  tasks: require('../../../assets/illustrations/natural-v1/tasks.webp'),
  agreements: require('../../../assets/illustrations/natural-v1/agreements.webp'),
  offers: require('../../../assets/illustrations/natural-v1/money.webp'),
  applications: require('../../../assets/illustrations/natural-v1/applications.webp'),
  send: require('../../../assets/illustrations/natural-v1/applications.webp'),
  chat: require('../../../assets/illustrations/natural-v1/chat.webp'),
  bell: require('../../../assets/illustrations/natural-v1/bell.webp'),
  document: require('../../../assets/illustrations/natural-v1/document.webp'),
  support: require('../../../assets/illustrations/natural-v1/support.webp'),
  vehicle: require('../../../assets/illustrations/natural-v1/vehicle.webp'),
  tool: require('../../../assets/illustrations/natural-v1/tool.webp'),
  remote: require('../../../assets/illustrations/natural-v1/remote.webp'),
  publish: require('../../../assets/illustrations/natural-v1/publish.webp'),
};

/** V17's separately prepared small illustration keeps the people readable in compact card feet. */
export const SMALL_MATERIAL_SUBJECTS: Partial<Record<string, number>> = {
  users: require('../../../assets/illustrations/v17/people-small.webp'),
};
