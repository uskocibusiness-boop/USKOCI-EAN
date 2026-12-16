import { useEffect } from 'react';
import { AppState, Platform } from 'react-native';
import * as Notifications from 'expo-notifications';
import AsyncStorage from '../../data/appStorage';
import { useConfirmSheet } from '../system/ConfirmSheet';
import { useSesija, sesijaSada } from '../../store/sesija';
import { nativePushDevice } from '../../data/nativePushDevice';
import { pushDeviceClientService } from '../../data/pushDeviceClientService';
import { notificationPreferencesClientService } from '../../data/notificationPreferencesClientService';
import type { NotificationPairWrite, NotificationRole } from '../../contracts/notificationPreferences';

/**
 * Owner, 16.12.2026: every build asks once, after sign-in, whether to turn notifications on, with one sentence of why.
 * Consent registers this device and switches the push transport on for both roles; "Ne sada" is remembered for the
 * account on this phone and never asked again (Podešavanja › Obaveštenja stays the way back). A saved PUSH_OFF choice
 * or a device the person disabled is never overridden.
 */
const askedKey = (accountId: string) => `uskoci.pushAsked.v1.${accountId}`;
const ROLES: readonly NotificationRole[] = ['REQUESTER', 'WORKER'];

export function PushEnrollment({ ready = false }: { ready?: boolean }) {
  const { user, accountRevision, sessionEpoch } = useSesija();
  const accountId = user?.id;
  const confirmation = useConfirmSheet();
  const ask = confirmation.ask;
  useEffect(() => {
    if ((Platform.OS !== 'android' && Platform.OS !== 'ios') || !ready || !accountId) return;
    const scope = { accountId, accountRevision };
    let live = true, attempted = false;
    const owns = () => live
      && sesijaSada().user?.id === accountId
      && sesijaSada().accountRevision === accountRevision
      && sesijaSada().sessionEpoch === sessionEpoch;
    async function registerAfterConsent() {
      // Registration is per native token, not per account. An account may
      // legitimately own another phone; that must not block enrollment here.
      // Never rotate or overwrite another phone's existing registration.
      // Android owns the permission decision. No permission means no RPC.
      const native = await nativePushDevice(true, owns);
      if (!owns() || native.kind !== 'READY') return;

      const existing = await pushDeviceClientService.read(scope, native.token);
      if (!owns() || !existing.ok) return;
      // Explicitly disabled registrations must stay disabled.
      if (existing.podatak.exists && !existing.podatak.active) return;
      if (existing.podatak.exists && existing.podatak.sessionBound) return;

      // Read both revisions before starting any writes. On a new DEV device,
      // the OS permission is the user's opt-in for this test build.
      const preferences = await Promise.all(ROLES.map(role =>
        notificationPreferencesClientService.read(scope.accountId, role)));
      if (!owns()) return;
      // A saved PUSH_OFF decision is not replaced by an OS permission grant.
      // Auto-opt-in is restricted to the first, as-yet-unconfigured DEV setup.
      if (preferences.some(item => item.exists && !item.settings.push_enabled)) return;

      const result = await pushDeviceClientService.set(
        scope, native.token, native.platform, true, existing.podatak.revision);
      if (!owns() || !result.ok) return;
      // Never broaden granular event subscriptions (opportunities, messages
      // etc.). Only enable the transport switch for the consenting DEV user.
      // Both sets in one server transaction (F-373): never one switched on and the other left behind.
      if (!owns()) return;
      const writes: NotificationPairWrite = {};
      ROLES.forEach((role, i) => {
        const saved = preferences[i];
        if (!saved.settings.push_enabled) writes[role] = { settings: { ...saved.settings, push_enabled: true }, expectedRevision: saved.revision };
      });
      if (Object.keys(writes).length) await notificationPreferencesClientService.saveBoth(scope.accountId, writes);
      // Let Settings perform the ordinary readback. Never log push tokens.
    }
    async function offer() {
      const permission = await Notifications.getPermissionsAsync();
      if (!owns()) return;
      // Already allowed on this phone: register without asking (saved OFF choices are still respected inside).
      if (permission.granted) return registerAfterConsent();
      if (!permission.canAskAgain || await AsyncStorage.getItem(askedKey(accountId!))) return;
      if (!owns()) return;
      ask({ title: 'Uključiti obaveštenja?',
        message: 'Javićemo Vam kada stigne prijava, poruka ili novi zadatak za Vas. Uvek možete da promenite izbor u Podešavanjima.',
        confirmLabel: 'Uključite obaveštenja', cancelLabel: 'Ne sada',
        onConfirm: async () => { await AsyncStorage.setItem(askedKey(accountId!), '1'); if (owns()) await registerAfterConsent(); },
        onCancel: () => { void AsyncStorage.setItem(askedKey(accountId!), '1'); } });
    }
    function attempt() {
      if (attempted || !owns() || AppState.currentState !== 'active') return;
      attempted = true;
      void offer().catch(() => {
        // Non-blocking: the existing Settings screen permits explicit retry.
        // Do not leak device tokens or identifiers to a diagnostic log.
        console.warn('USKOCI_DEV_PUSH_AUTO_ENROLL_UNCONFIRMED');
      });
    }
    const listener = AppState.addEventListener('change', state => {
      if (state === 'active') attempt();
    });
    attempt();
    return () => { live = false; listener.remove(); };
  }, [ready, accountId, accountRevision, sessionEpoch, ask]);
  return confirmation.sheet;
}
