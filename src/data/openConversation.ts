import { useFocusEffect } from 'expo-router';
import { useCallback } from 'react';

/**
 * The conversation the person is looking at right now (owner, 17.12.2026: a message from the open chat must not ring and
 * show a banner; it is already on the screen). One value for the app: a Dogovor id (its messages and its group) or an
 * application id (the chat before a Dogovor). Set while the chat is focused and visible, cleared when it is not.
 */
let open: string | null = null;

export function openConversationId(): string | null { return open; }

export function useOpenConversation(id: string | null | undefined, visible: boolean): void {
  const key = visible && id ? id.toLowerCase() : null;
  useFocusEffect(useCallback(() => {
    if (!key) return;
    open = key;
    return () => { if (open === key) open = null; };
  }, [key]));
}
