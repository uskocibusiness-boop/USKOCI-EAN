import { useCallback, useRef } from 'react';
import { AppState } from 'react-native';
import { router, useFocusEffect } from 'expo-router';
import { SafeAreaView } from 'react-native-safe-area-context';
import type { ConversationInboxItem } from '../../../contracts/conversationInbox';
import { useConversationInbox } from '../../../hooks/useConversationInbox';
import { useSesija, sesijaSada } from '../../../store/sesija';
import { ConversationInboxPresentation } from '../../../ui/messages/ConversationInboxPresentation';
import { ScreenHeader } from '../../../ui/system/ScreenHeader';
import { ProfileMenuEntry } from '../../../ui/profile/ProfileMenuEntry';
import { sys } from '../../../ui/system/tokens';
import { useSyncRef } from '../../../hooks/useSyncRef';

export default function Poruke() {
  return <ConversationInbox />;
}

function ConversationInbox() {
  const { state, model } = useConversationInbox();
  const { user, accountRevision } = useSesija();
  const accountId = user?.id;
  const visit = useRef<object | null>(null), navigating = useRef(false);
  useFocusEffect(useCallback(() => {
    const token = {}; visit.current = token; navigating.current = false;
    return () => { if (visit.current === token) visit.current = null; };
  // eslint-disable-next-line react-hooks/exhaustive-deps -- identity key: rebuilt only when these values change (stale-answer fence)
  }, [model]));
  const active = () => visit.current !== null && !navigating.current && !!accountId
    && !['background', 'inactive'].includes(AppState.currentState ?? '')
    && sesijaSada().user?.id === accountId && sesijaSada().accountRevision === accountRevision;
  const navigate = (action: () => void) => { if (active()) { navigating.current = true; action(); } };
  const open = (row: ConversationInboxItem) => {
    if (!active() || !model.canOpen(row)) return;
    // Route IDs are intents only. Each destination independently reauthorizes the Agreement/history.
    navigate(() => row.kind === 'APPLICATION'
      ? router.push({ pathname: '/razgovor-prijave', params: { responseId: row.routeAgreementId } } as any)
      : row.kind === 'GROUP'
      ? router.push({ pathname: '/dogovor/[id]/grupa', params: { id: row.routeAgreementId, from: 'poruke' } })
      : router.push({ pathname: '/dogovor/[id]', params: { id: row.routeAgreementId, tab: 'poruke', from: 'poruke' } }));
  };
  const latestOpen = useRef(open); useSyncRef(latestOpen, open);
  const onOpen = useCallback((row: ConversationInboxItem) => latestOpen.current(row), []);
  const onProfile = () => navigate(() => router.push('/profil'));
  return <SafeAreaView edges={['top', 'left', 'right']} style={{ flex: 1, backgroundColor: sys.color.surface }}>
    <ConversationInboxPresentation items={state.page?.items ?? null} loading={state.loading} refreshing={state.refreshing}
      error={(!state.page && !!state.error) || state.error === 'load' || state.error === 'refresh'} paging={state.paging} pageError={state.error === 'page'}
      hasMore={!!state.page?.nextCursor} openingDisabled={state.stale} onOpen={onOpen}
      onRefresh={() => { if (active()) void model.refresh(); }} onLoadMore={() => { if (active()) void model.more(); }}
      onAgreements={() => navigate(() => router.navigate('/dogovori'))}
      // The visible section title is owned by this fixed header, not repeated in the scrolling list.
      titleInHeader header={<ScreenHeader title="Poruke" showTitle onProfile={onProfile} profileEntry={<ProfileMenuEntry />} />} />
  </SafeAreaView>;
}
