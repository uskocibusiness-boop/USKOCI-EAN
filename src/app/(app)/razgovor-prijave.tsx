import { bubbleShape } from '../../ui/messages/bubbleShape';
import { useCallback, useEffect, useRef, useState } from 'react';
import { FlatList, KeyboardAvoidingView, Platform, StyleSheet, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { router, useFocusEffect, useLocalSearchParams } from 'expo-router';
import { useChangeRefresh } from '../../hooks/useChangeRefresh';
import { applicationChatClientService, type ApplicationChat } from '../../data/applicationChatClientService';
import { noviUuidZahtevId } from '../../lib/idempotencija';
import { vreme } from '../../lib/vreme';
import { T } from '../../ui/Text';
import { Press } from '../../ui/Press';
import { Glyph } from '../../ui/system/Glyph';
import { ScreenChrome } from '../../ui/system/ScreenChrome';
import { sys } from '../../ui/system/tokens';
import { useOpenConversation } from '../../data/openConversation';

/**
 * A conversation about one application, before any Dogovor (owner, 16.12.2026). The task owner writes first; the person who
 * applied answers. Once the person is chosen, the conversation goes on in the Dogovor. Read on focus and every few seconds
 * while open; a send keeps its own request id so a retry never writes twice.
 */
export default function ApplicationChatRoute() {
  const params = useLocalSearchParams<{ responseId?: string; title?: string }>();
  const responseId = typeof params.responseId === 'string' ? params.responseId : '';
  const hint = typeof params.title === 'string' && params.title ? params.title : null;
  const [chat, setChat] = useState<ApplicationChat | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [draft, setDraft] = useState('');
  const [sending, setSending] = useState(false);
  const pendingId = useRef<string | null>(null);
  const live = useRef(false);

  const shown = useRef(false);
  // The read depends only on the conversation; it once depended on the shown messages too, so every read made a new read
  // function and the focus effect ran it again at once (phone, 17.12.2026: 32 reads in 4 seconds).
  const read = useCallback(async () => {
    const result = await applicationChatClientService.read(responseId);
    if (!live.current) return;
    // Once a Dogovor exists these messages continue in its private thread (copied there on selection): go straight to it.
    if (result.ok && result.podatak.agreementId) { router.replace({ pathname: '/dogovor/[id]', params: { id: result.podatak.agreementId, tab: 'poruke' } } as any); return; }
    if (result.ok) { shown.current = true; setChat(result.podatak); setError(null); } else if (!shown.current) setError(result.poruka);
  }, [responseId]);
  useFocusEffect(useCallback(() => {
    live.current = true; void read();
    return () => { live.current = false; };
  }, [read]));
  // A new message from the other side arrives as the app-wide change signal, not by polling.
  useChangeRefresh(['messages', 'applications'], read, !!responseId);
  useOpenConversation(responseId, true);
  useEffect(() => () => { live.current = false; }, []);

  const send = async () => {
    const text = draft.trim();
    if (!text || sending || !chat?.canWrite || !chat.open) return;
    setSending(true); setError(null);
    pendingId.current ??= noviUuidZahtevId();
    const result = await applicationChatClientService.send(responseId, text, pendingId.current);
    if (!live.current) return;
    setSending(false);
    if (result.ok) { pendingId.current = null; setDraft(''); void read(); } else setError(result.poruka);
  };

  const footer = !chat ? null : chat.moved ? 'Dogovor je nastao. Razgovor nastavite u Dogovoru.'
    : !chat.open ? 'Prijava više nije aktivna, pa razgovor nije moguć.'
      : !chat.canWrite ? 'Razgovor započinje naručilac. Kada Vam piše, ovde možete da odgovorite.' : null;
  const messages = chat ? [...chat.messages].reverse() : [];

  return <SafeAreaView edges={['top', 'left', 'right', 'bottom']} style={s.screen}>
    <ScreenChrome variant="detail" title={chat?.otherName ?? hint ?? 'Razgovor o prijavi'} subtitle={chat?.taskTitle ?? undefined} onBack={() => router.canGoBack() ? router.back() : router.dismissTo('/')} />
    <KeyboardAvoidingView style={s.flex} behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
      <FlatList inverted data={messages} keyExtractor={item => item.id} contentContainerStyle={s.list}
        ListFooterComponent={chat && chat.messages.length === 0 ? <T variant="note" tone="muted" style={s.empty}>
          {chat.role === 'REQUESTER' ? 'Pitajte osobu koja se prijavila sve što Vam je važno pre izbora. Tačna adresa i telefon ostaju skriveni do Dogovora.'
            : 'Naručilac Vam još nije pisao.'}</T> : undefined}
        renderItem={({ item }) => <View style={[s.bubble, bubbleShape({ mine: item.mine, first: true, last: true }), item.mine ? s.mine : s.theirs]}>
          <T variant="body" style={item.mine ? s.mineText : undefined}>{item.body}</T>
          <T variant="meta" style={[s.time, item.mine && s.mineMeta]}>{vreme(item.createdAt)}</T>
        </View>} />
      {error ? <T variant="note" tone="danger" accessibilityRole="alert" style={s.note}>{error}</T> : null}
      {footer ? <T variant="note" tone="muted" style={s.note}>{footer}</T>
        : chat ? <View style={s.composer}>
          <TextInput value={draft} onChangeText={setDraft} placeholder="Poruka" multiline maxLength={2000}
            accessibilityLabel="Poruka" style={s.input} placeholderTextColor={sys.color.muted} editable={!sending} />
          <Press accessibilityRole="button" accessibilityLabel="Pošaljite poruku" disabled={sending || !draft.trim()}
            onPress={() => { void send(); }} style={[s.send, !!draft.trim() && s.sendReady]}>
            <Glyph name="send" size={20} tone={draft.trim() ? 'onGreen' : 'muted'} />
          </Press>
        </View> : null}
    </KeyboardAvoidingView>
  </SafeAreaView>;
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: sys.color.surface },
  flex: { flex: 1 },
  list: { padding: sys.space.base, gap: sys.space.sm },
  empty: { textAlign: 'center', paddingHorizontal: sys.space.lg, paddingVertical: sys.space.lg },
  bubble: { maxWidth: '82%', paddingHorizontal: 14, paddingVertical: 10, gap: 2 },
  mine: { alignSelf: 'flex-end' },
  theirs: { alignSelf: 'flex-start' },
  mineText: { color: sys.color.onGreen },
  time: { color: sys.color.muted, alignSelf: 'flex-end' },
  mineMeta: { color: sys.color.onGreen, opacity: 0.8 },
  note: { paddingHorizontal: sys.space.base, paddingVertical: sys.space.sm, textAlign: 'center' },
  composer: { flexDirection: 'row', alignItems: 'flex-end', gap: sys.space.sm, padding: sys.space.sm,
    borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: sys.color.line },
  input: { flex: 1, minHeight: 44, maxHeight: 140, borderRadius: 22, paddingHorizontal: 16, paddingVertical: 10,
    backgroundColor: sys.color.ground, color: sys.color.ink, fontSize: 16 },
  send: { width: 44, height: 44, borderRadius: 22, alignItems: 'center', justifyContent: 'center', backgroundColor: sys.color.ground },
  sendReady: { backgroundColor: sys.color.green },
});
