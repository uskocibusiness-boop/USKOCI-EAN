import { useCallback, useEffect, useInsertionEffect, useState, useSyncExternalStore } from 'react';
import { AppState } from 'react-native';
import { useFocusEffect } from 'expo-router';
import { sesijaSada, useSesija } from '../../store/sesija';
import { supabaseKlijent, supabaseKonfigurisan } from '../../data/supabaseClient';
import { readPublicSupabaseConfig } from '../../data/publicSupabaseConfig';
import { noviUuidZahtevId } from '../../lib/idempotencija';
import { HoldToTalkController, type HoldToTalkOptions } from './holdToTalk';
import { createNativeSpeechAdapter } from './nativeSpeechAdapter';
import { SPEECH_LIMITS } from './speechProtocol';

/**
 * The speech privacy notice. Round 4 review (ra item 1, 2026-09-24): the middle sentence used to say the text reaches the
 * conversation only after "Pošaljite", which stopped being true when held speech started sending on release (owner,
 * 2026-09-23) in both conversations and in voice mode. It now says what the app does; the other sentences are unchanged.
 * Privacy copy: recorded for the owner's review.
 */
export const VOICE_PROCESSING_NOTICE = 'Zvuk se prolazno šalje Google servisu radi transkripcije. USKOČI ne čuva audio snimke. Kad pustite mikrofon, ili u glasovnom režimu ponovo dodirnete, izgovoreni tekst odmah odlazi u razgovor. Ako uključite „Pregledajte pre slanja“ ili koristite čitač ekrana, tekst najpre stiže u polje za poruku i šalje se tek kad izaberete Pošaljite. Google može privremeno obrađivati podatke globalno radi bezbednosti plaćenog servisa.';

type HoldToTalkHookOptions = {
  /** A getter exposes a lazily opened id before React's next render. Null disables speech. */
  conversationId: string | null | (() => string | null);
  prepareConversation?: HoldToTalkOptions['prepareConversation'];
  onTranscript: HoldToTalkOptions['onTranscript'];
  isAiSpeaking?: () => boolean;
};

function conversationIdOf(options: HoldToTalkHookOptions) {
  return typeof options.conversationId === 'function' ? options.conversationId() : options.conversationId;
}

/**
 * One controller per mounted hook, with the latest committed options and the focus it answers to (WI-40: they live in this
 * closure instead of refs, so the controller is created once without handing refs to it while drawing).
 */
function createHoldToTalk(initial: HoldToTalkHookOptions) {
  let latest = initial, focused = false;
  const controller = new HoldToTalkController({
    adapter: createNativeSpeechAdapter({ newOperationId: noviUuidZahtevId,
      async getConnection(session, signal) {
        const current = sesijaSada();
        if (signal.aborted || current.user?.id !== session.accountId || current.accountRevision !== session.accountRevision
          || conversationIdOf(latest) !== session.conversationId || !current.session?.access_token) return null;
        const publicConfig = readPublicSupabaseConfig();
        return publicConfig ? { ...publicConfig, accessToken: current.session.access_token } : null;
      } }),
    getScope: () => {
      const current = sesijaSada(), conversationId = conversationIdOf(latest);
      return focused && current.user?.id && conversationId !== null && (conversationId || latest.prepareConversation)
        ? { accountId: current.user.id, accountRevision: current.accountRevision, conversationId } : null;
    },
    prepareConversation: input => latest.prepareConversation?.(input) ?? Promise.resolve(null),
    isAiSpeaking: () => latest.isAiSpeaking?.() ?? false,
    onTranscript: input => latest.onTranscript(input),
    limits: { permissionMs: 30000, captureMs: SPEECH_LIMITS.captureMs, finalizationMs: SPEECH_LIMITS.finalizationMs },
  });
  return { controller, setOptions(options: HoldToTalkHookOptions) { latest = options; }, setFocused(value: boolean) { focused = value; } };
}

export function useHoldToTalk(options: HoldToTalkHookOptions) {
  const { user, accountRevision } = useSesija();
  const [voice] = useState(() => createHoldToTalk(options));
  // The latest committed options, written before any layout effect or event of the commit (as useSyncRef does).
  useInsertionEffect(() => { voice.setOptions(options); });
  const controller = voice.controller;
  const renderedConversationId = conversationIdOf(options);
  const state = useSyncExternalStore(controller.subscribe, controller.getSnapshot, controller.getSnapshot);
  useEffect(() => { controller.contextChanged(); }, [controller, user?.id, accountRevision, renderedConversationId]);
  useFocusEffect(useCallback(() => {
    voice.setFocused(true); controller.setForeground(AppState.currentState === 'active');
    return () => { voice.setFocused(false); controller.cancel('navigation'); };
  }, [voice, controller]));
  useEffect(() => {
    const app = AppState.addEventListener('change', next => controller.setForeground(next === 'active'));
    // Auth callbacks fence native input immediately; no need to wait for the next React render.
    const auth = supabaseKonfigurisan() ? supabaseKlijent().auth.onAuthStateChange(() => controller.contextChanged()) : null;
    return () => { app.remove(); auth?.data.subscription.unsubscribe(); controller.cancel('dispose'); };
  }, [controller]);
  return { controller, state };
}
