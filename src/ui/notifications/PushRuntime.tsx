import { useEffect, useRef } from 'react';
import { AppState, Platform } from 'react-native';
import * as Notifications from 'expo-notifications';
import { router } from 'expo-router';
import { pendingRoute } from '../../store/pendingRoute';
import { messagePushIntent, ownsMessagePush } from '../../store/messagePushIntent';
import { publicPushTarget } from './pushTarget';
import { useSesija, sesijaSada } from '../../store/sesija';
import { nativePushDevice } from '../../data/nativePushDevice';
import { notificationPreferencesClientService } from '../../data/notificationPreferencesClientService';
import { pushDeviceClientService, revokePushBeforeLogout } from '../../data/pushDeviceClientService';
import { createForegroundAlertPolicy } from './foregroundAlertPolicy';
import { foregroundNotificationAudio } from '../../data/foregroundNotificationAudio';
import { readForegroundEvent } from '../../data/inboxClientService';
import { openConversationId } from '../../data/openConversation';
import { isPublicInboxNotification } from './publicInboxCopy';
import { useSyncRef } from '../../hooks/useSyncRef';

/** Fixed owned Inbox navigation + permitted enrollment and rotation for the current session.
 * Mount once under the existing router/Auth runtime. Never asks OS permission,
 * enables a preference, accepts a payload URL or interprets push as delivery.
 */
export function PushRuntime({ ready = false }: { ready?: boolean }) {
 const { user, accountRevision, sessionEpoch } = useSesija(); const accountId = user?.id;
 const seen = useRef(new Set<string>()), blocked = useRef(new Set<string>()), tapRevision = useRef(0);
 const coldStart = useRef<'not-started' | 'done' | {
  accountId: string; accountRevision: number; startedAtTap: number;
  response: Promise<Notifications.NotificationResponse | null>;
 }>('not-started');
 const foregroundAlerts = useRef(createForegroundAlertPolicy());
 const rendered = useRef({ ready, accountId, accountRevision, sessionEpoch });
 useSyncRef(rendered, { ready, accountId, accountRevision, sessionEpoch });
 useEffect(() => {
  if (!ready || !accountId || (Platform.OS !== 'ios' && Platform.OS !== 'android')) return;
  let alive = true, pending = false, generation = 0;
  let activeTimer: ReturnType<typeof setTimeout> | undefined;
  const scope = { accountId, accountRevision };
  const identity = { ...scope, sessionEpoch };
  const owned = () => {
   const owner = rendered.current;
   // Auth/recovery or account closure can retire readiness in the render before
   // passive cleanup. Retained token callbacks and in-flight native reads must
   // stop at the same boundary as notification presentation and navigation.
   return alive && owner.ready && owner.accountId === accountId && owner.accountRevision === accountRevision
    && owner.sessionEpoch === sessionEpoch && sesijaSada().user?.id === accountId
    && sesijaSada().accountRevision === accountRevision && sesijaSada().sessionEpoch === sessionEpoch;
  };
  let foreground = AppState.currentState === 'active';
  const foregroundChecks = new Map<string, { controller: AbortController; result: Promise<{ entityId: string | null } | null> }>();
  const visible = () => owned() && foreground && AppState.currentState === 'active';
  function checkForegroundEvent(eventId: string, eventType: string): Promise<{ entityId: string | null } | null> {
   const key = eventId + ':' + eventType;
   const existing = foregroundChecks.get(key);
   if (existing) return existing.result;
   const controller = new AbortController();
   let finishStopped: () => void = () => {};
   const stopped = new Promise<null>(resolve => { finishStopped = () => resolve(null); });
   controller.signal.addEventListener('abort', finishStopped, { once: true });
   // SDK57 requires a response within three seconds. An unconfirmed recipient
   // stays silent; the durable Inbox is unaffected. Native abort is not assumed
   // to settle a transport that has stopped responding.
   const timer = setTimeout(() => controller.abort(), 1200);
   const result = Promise.race([
    Promise.resolve().then(() => readForegroundEvent(eventId, eventType, scope, controller.signal)).catch(() => null),
    stopped,
   ]).finally(() => {
    clearTimeout(timer); controller.signal.removeEventListener('abort', finishStopped); controller.abort();
    if (foregroundChecks.get(key)?.controller === controller) foregroundChecks.delete(key);
   });
   foregroundChecks.set(key, { controller, result });
   return result;
  }
  void foregroundNotificationAudio.load();
  Notifications.setNotificationHandler({ handleNotification: async notification => {
   if (!visible() || !isPublicInboxNotification(notification))
    return foregroundAlerts.current(notification, false, foregroundNotificationAudio.snapshot());
   const target = publicPushTarget(notification.request.content.data)!;
   const event = target.kind === 'INBOX' ? null : await checkForegroundEvent(target.eventId,
    target.kind === 'APPLICATION_EVENT' ? target.eventType
     : target.kind === 'MESSAGE_EVENT' ? 'MESSAGE_RECEIVED' : 'OPPORTUNITY_AVAILABLE');
   // Owner, 17.12.2026: a message from the conversation already open on the screen neither rings nor shows a banner.
   const inOpenChat = target.kind === 'MESSAGE_EVENT' && !!event?.entityId && event.entityId === openConversationId();
   const confirmed = (target.kind === 'INBOX' || !!event) && !inOpenChat;
   // Recheck the account, session, readiness and foreground after the read.
   // Legacy generic events retain their existing generic-only presentation;
   // they cannot prove recipient ownership without a future server envelope.
   return foregroundAlerts.current(notification, confirmed && visible(), foregroundNotificationAudio.snapshot());
  } });
  const remember = (set: Set<string>, value: string, max: number) => { set.add(value); if (set.size > max) set.delete(set.values().next().value!); };
  function tap(response: Notifications.NotificationResponse | null, cold = false) {
   const request = response?.notification?.request, data = request?.content?.data;
   const target = publicPushTarget(data);
   if (!request || typeof request.identifier !== 'string' || request.identifier.length < 1 || request.identifier.length > 256 || !target) return;
   if (seen.current.has(request.identifier)) return;
   // A late old-account event is consumed, so a new account cannot replay it.
   remember(seen.current, request.identifier, 128);
   // Rendering Auth/recovery retires navigation before the old listener's effect cleanup.
   const owner = rendered.current;
   if (!owned() || !owner.ready || owner.accountId !== accountId || owner.accountRevision !== accountRevision
    || owner.sessionEpoch !== sessionEpoch) return;
   // On a cold start this runs beside the root layout's return-target consumer, and neither waits
   // for the other: the consumer resolves a stored intent and replaces the route, which lands on
   // top of the Inbox this push just opened. Recording the same destination makes the order stop
   // mattering — whichever of the two finishes last, both of them mean the Inbox.
   tapRevision.current += 1;
   const prior = messagePushIntent.snapshot();
   if (prior && ownsMessagePush(prior, identity)) pendingRoute.delivered(prior.coldRoute, prior);
   const coldRoute = cold ? pendingRoute.remember('/obavestenja') : null;
   if (target.kind === 'MESSAGE_EVENT') messagePushIntent.remember(target.eventId, identity, coldRoute);
   else if (target.kind === 'OPPORTUNITY_EVENT') messagePushIntent.rememberOpportunity(target.eventId, identity, coldRoute);
   else if (target.kind === 'APPLICATION_EVENT') messagePushIntent.rememberApplication(target.eventId, target.eventType, identity, coldRoute);
   else messagePushIntent.clear();
   // Reuse an already open Inbox instead of stacking another copy on each tap.
   router.navigate('/obavestenja');
   void Notifications.clearLastNotificationResponseAsync().catch(() => undefined);
  }
  function reconcile() {
   if (!owned() || !foreground || pending) return;
   pending = true; generation += 1; const operation = generation;
   const current = () => owned() && operation === generation;
   const timer = setTimeout(() => { if (operation === generation) { generation += 1; pending = false; } }, 20000);
   activeTimer = timer;
   void (async () => {
    const existing = await pushDeviceClientService.sessionDevice(scope);
    if (!current() || !existing.ok || existing.podatak.kind === 'AMBIGUOUS') return;
    const native = await nativePushDevice(false, current);
    if (!current()) return;
    if (native.kind === 'DENIED' || native.kind === 'PERMISSION_REQUIRED') {
     if (existing.podatak.kind === 'DEVICE') await revokePushBeforeLogout(scope);
     return;
    }
    if (native.kind !== 'READY') return;
    if (existing.podatak.kind === 'NONE') {
     // Login/account switch may legitimately leave this session without a device.
     // Only already-granted OS consent and current account push preferences
     // permit enrollment. Never prompt or modify preferences in this runtime.
     if (!visible()) return;
     const [requester, worker] = await Promise.all([
      notificationPreferencesClientService.read(scope.accountId, 'REQUESTER'),
      notificationPreferencesClientService.read(scope.accountId, 'WORKER'),
     ]);
     if (!current() || !visible() || !(requester.settings.push_enabled || worker.settings.push_enabled)) return;
     const held = await pushDeviceClientService.read(scope, native.token);
     if (!current() || !visible() || !held.ok || held.podatak.sessionBound) return;
     // A parallel explicit settings write could have registered another token.
     const latest = await pushDeviceClientService.sessionDevice(scope);
     if (!current() || !visible() || !latest.ok || latest.podatak.kind !== 'NONE') return;
     const key = `enroll:${accountId}:${accountRevision}:${sessionEpoch}:${held.podatak.revision}:${native.token}`;
     if (blocked.current.has(key)) return;
     remember(blocked.current, key, 32);
     const result = await pushDeviceClientService.set(scope, native.token, native.platform, true, held.podatak.revision);
     if (!current()) return;
     if (result.ok) blocked.current.delete(key);
     else await pushDeviceClientService.sessionDevice(scope); // readback only; do not blindly replay
     return;
    }
    // Existing-device rotation keeps the previous owned-session fence.
    if (existing.podatak.kind !== 'DEVICE') return;
    const previous = existing.podatak;
    if (previous.platform !== native.platform || previous.token === native.token) return;
    const key = `${accountId}:${accountRevision}:${previous.id}:${previous.revision}:${native.token}`;
    if (blocked.current.has(key)) return;
    // Persist an immutable uncertainty fence before the write. Readback can
    // discover the new registration; an unchanged old row isn't a retry receipt.
    remember(blocked.current, key, 32);
    const result = await pushDeviceClientService.rotate(scope, previous, native.token, native.platform);
    if (!current()) return;
    if (result.ok) blocked.current.delete(key);
    else await pushDeviceClientService.sessionDevice(scope); // read only; no replay
   })().catch(() => undefined).finally(() => { clearTimeout(timer); if (activeTimer === timer) activeTimer = undefined; if (operation === generation) pending = false; });
  }
  const responseListener = Notifications.addNotificationResponseReceivedListener(tap);
  const tokenListener = Notifications.addPushTokenListener(reconcile);
  const appListener = AppState.addEventListener('change', state => {
   const returning = state === 'active' && !foreground;
   foreground = state === 'active';
   if (returning) reconcile();
  });
  if (coldStart.current === 'not-started') {
   coldStart.current = { accountId, accountRevision, startedAtTap: tapRevision.current,
    response: Promise.resolve().then(() => Notifications.getLastNotificationResponseAsync()).catch(() => null) };
  }
  const startup = coldStart.current;
  if (typeof startup === 'object') {
   if (startup.accountId !== accountId || startup.accountRevision !== accountRevision) coldStart.current = 'done';
   else void startup.response.then(response => {
    // A token renewal replaces this effect, not the account's pending native
    // response. Only the latest owned effect may consume it. A newer real tap
    // still wins, including when it happened before that token renewal.
    if (!owned() || coldStart.current !== startup) return;
    coldStart.current = 'done';
    if (tapRevision.current === startup.startedAtTap) tap(response, true);
   });
  }
  reconcile();
  return () => {
   alive = false; generation += 1; Notifications.setNotificationHandler(null);
   for (const check of foregroundChecks.values()) check.controller.abort();
   foregroundChecks.clear();
   const intent = messagePushIntent.snapshot();
   if (intent && ownsMessagePush(intent, identity)) {
    pendingRoute.delivered(intent.coldRoute, intent); messagePushIntent.retire(intent.serial);
   }
   if (activeTimer !== undefined) clearTimeout(activeTimer); responseListener.remove(); tokenListener.remove(); appListener.remove();
  };
 }, [ready, accountId, accountRevision, sessionEpoch]);
 return null;
}
