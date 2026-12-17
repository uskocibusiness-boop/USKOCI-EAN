import { memo, useCallback, useMemo, type ReactNode } from 'react';
import { FlatList, StyleSheet, View, type ListRenderItemInfo } from 'react-native';
import type { ConversationInboxItem } from '../../contracts/conversationInbox';
import { DOGOVORENA_ZONA } from '../../lib/dogovorenoVreme';
import { inicijali } from '../../lib/inicijali';
import { trenutak, type Trenutak } from '../../lib/trenutak';
import { T } from '../Text';
import { Avatar } from '../system/Avatar';
import { Glyph } from '../system/Glyph';
import { StateView } from '../system/StateView';
import { Surface } from '../system/Surface';
import { layout } from '../system/layout';
import { neprocitanih, osoba } from '../system/plural';
import { useLayoutClass } from '../system/textScale';
import { sys } from '../system/tokens';
import { usePullRefresh } from '../system/usePullRefresh';
import { V2Action } from '../v2/V2Action';
import { TimedRow } from '../notifications/TimedRow';
import { ILLUSTRATION_ASSETS } from '../v3/UskociVisuals';

/**
 * The admitted reader's contract owns these facts (`MY_CONVERSATIONS_PAGE_V1`). Two things the Poruke design draws are NOT in that
 * projection today, so nothing invents group size ("Grupa · 3 osobe"). The inbox
 * reader supplies private Agreement closure; group lifecycle remains unknown.
 */
export type ConversationInboxRow = ConversationInboxItem & Readonly<{ memberCount?: number }>;
export const conversationRowKey = (row: ConversationInboxRow): string => `${row.kind}:${row.id}`;

export type ConversationInboxPresentationProps = {
  /** null means no authoritative page yet; [] is a successfully read empty inbox. Order is the server's order. */
  items: readonly ConversationInboxRow[] | null;
  loading: boolean; refreshing: boolean; error: boolean;
  paging: boolean; pageError: boolean; hasMore: boolean;
  /** Account/focus retirement and navigation admission belong to the caller. */
  disabled?: boolean; openingDisabled?: boolean; openingKey?: string | null;
  unavailableKeys?: ReadonlySet<string>; openErrorKey?: string | null;
  onOpen: (row: ConversationInboxRow) => void; onRefresh: () => void; onLoadMore: () => void;
  /** Only supply an already-authorized photo node, drawn at 44. The presentation never fetches photos or message media. */
  renderAvatar?: (row: ConversationInboxRow) => ReactNode;
  /** Optional route chrome, outside the scrolling list. Does not create a bell or any data read. */
  header?: ReactNode;
  /** The supplied chrome already contains the visible section heading. Default keeps standalone/gallery rendering. */
  titleInHeader?: boolean;
  /** The existing Dogovori screen includes Agreements without messages. Optional real route callback only. */
  onAgreements?: () => void;
  bottomInset?: number; zona?: string; sada?: Date;
};

type ListItem = { key: string; item: ConversationInboxRow; moment: Trenutak | null; closed: boolean | undefined };

/**
 * One row per conversation, in the server's order. Do not sort/group by counterpart or event time: multiple tasks with one
 * person are distinct conversations. The moment of the last message is read in SERBIAN time unless the caller names a zone.
 */
export function conversationInboxRows(items: readonly ConversationInboxRow[], options: { zona?: string; sada?: Date } = {}): ListItem[] {
  const zone = { zona: options.zona ?? DOGOVORENA_ZONA, ...(options.sada ? { sada: options.sada } : {}) };
  return items.map(item => ({ key: conversationRowKey(item), item, moment: trenutak(item.lastMessage.createdAt, zone),
    closed: item.closed ?? undefined }));
}

/**
 * What stands at the end of the name's line (proposal J2): the clock for a message of today, otherwise the day as the app says it
 * ("Juče", "3. okt"). Never both: the list has no day headings, so the stamp carries the day.
 */
export const conversationStamp = (moment: Trenutak | null): string | null => moment ? moment.dan === 'Danas' ? moment.sat : moment.dan : null;

/** The row's first line: the other person, or the group (with its size when the reader knows it). */
export function conversationTitle(item: ConversationInboxRow): string {
  if (item.kind === 'GROUP') return item.memberCount && item.memberCount > 0 ? `Grupa · ${osoba(item.memberCount)}` : 'Grupa';
  return item.counterpart?.displayName?.trim() || 'Razgovor';
}

/** Preserve a media caption as well as kind. No invented duration, sender identity or delivery/read status. */
export function conversationPreview(message: ConversationInboxRow['lastMessage']): string {
  const caption = message.preview?.trim();
  const content = message.kind === 'PHOTO' ? ['Fotografija', caption].filter(Boolean).join(' · ')
    : message.kind === 'VOICE' ? ['Glasovna poruka', caption].filter(Boolean).join(' · ')
      : caption || 'Tekst poruke nije dostupan';
  return `${message.mine ? 'Vi: ' : ''}${content}`;
}

/** Keep message punctuation when joining facts for a screen reader; a preview ending in a full stop must not become "..". */
const spokenFacts = (facts: (string | null)[]): string => facts.filter((fact): fact is string => Boolean(fact))
  .reduce((speech, fact) => speech ? `${speech}${/[.!?…]$/u.test(speech) ? ' ' : '. '}${fact}` : fact, '');

const EMPTY_KEYS: ReadonlySet<string> = new Set();
const EMPTY_ITEMS: readonly ConversationInboxRow[] = [];
const rowKey = (row: ListItem) => row.key;

export function ConversationInboxPresentation({ items, loading, refreshing, error, paging, pageError, hasMore,
  disabled = false, openingDisabled = false, openingKey = null, unavailableKeys = EMPTY_KEYS, openErrorKey = null,
  onOpen, onRefresh, onLoadMore, renderAvatar, header, titleInHeader = false, onAgreements, bottomInset = 0, zona, sada,
}: ConversationInboxPresentationProps) {
  const rows = useMemo(() => conversationInboxRows(items ?? EMPTY_ITEMS, { zona, sada }), [items, zona, sada]);
  const shown = rows;
  const reading = loading || refreshing;
  const readDisabled = disabled || reading || paging;
  const openDisabled = disabled || openingDisabled || openingKey !== null;
  // Keep RefreshControl mounted while reading; the caller still owns async single-flight admission.
  const refresh = useCallback(() => { if (!readDisabled) onRefresh(); }, [readDisabled, onRefresh]);
  // The pull spinner is for a pull only: a read the screen starts by itself (a tab switched back, a focus) used to raise it, and on Android
  // it is a white disc over the top of the list, which sat half grown on the Aktivni/Završeni switch on the owner's phone (8 Oct 2026).
  const pull = usePullRefresh(refresh, reading);
  const renderItem = useCallback(({ item: row }: ListRenderItemInfo<ListItem>) => <View style={s.conversationCard}>
    <ConversationRow item={row.item} moment={row.moment} closed={row.closed === true}
    unavailable={unavailableKeys.has(row.key)} failed={openErrorKey === row.key} opening={openingKey === row.key}
    openDisabled={openDisabled} onOpen={onOpen} photo={renderAvatar?.(row.item)} />
  </View>,
  [unavailableKeys, openErrorKey, openingKey, openDisabled, onOpen, renderAvatar]);

  const notice = items !== null && error ? <Surface kind="note" style={s.notice}>
    <T variant="note" accessibilityRole="alert">Razgovori nisu osveženi.</T>
    <T variant="note" tone="muted">{items.length > 0
      ? 'Poslednji učitani razgovori ostaju prikazani. Osvežite ih da nastavite.'
      : 'Pokušajte ponovo da proverite ima li novih razgovora.'}</T>
    <V2Action label="Osvežite razgovore" kind="quiet" compact onPress={onRefresh} disabled={readDisabled} loading={reading} />
  </Surface> : null;
  const listHeader = <View style={s.heading}>
    {!titleInHeader ? <T variant="pageTitle" accessibilityRole="header">Poruke</T> : null}
    {notice}
  </View>;

  const incomplete = hasMore || pageError || paging;
  const emptyTitle = incomplete ? 'Razgovori još nisu učitani do kraja' : 'Još nema razgovora';
  const emptyBody = incomplete ? 'Učitajte starije razgovore da nastavite pregled.' : 'Razgovor započinjete iz Dogovora.';
  const empty = items === null
    ? error && !reading
      ? <StateView kind="error" title="Razgovori nisu učitani" body="Pokušajte ponovo da učitate razgovore."
          primary={{ label: 'Pokušajte ponovo', onPress: onRefresh, disabled: readDisabled }} />
      // Owner, 26.11.2026: the shape of the list that is coming, the same placeholders as every other list of the app.
      : <StateView kind="loading" title="Učitavamo razgovore…" skeleton={{ count: 4, rows: 2, face: true }} />
    : error ? null
      // Nobody has talked yet: clean empty state with direct action to Agreements
      : <StateView kind="empty" hero compact={false} art="chat" illustration={ILLUSTRATION_ASSETS.emptyMessages} title={emptyTitle} body={emptyBody}
          primary={onAgreements && emptyTitle === 'Još nema razgovora' ? { label: 'Otvorite Dogovore', onPress: onAgreements, disabled: openDisabled } : undefined} />;
  const footer = items !== null && (hasMore || pageError || paging) ? <View style={s.footer}>
    {pageError ? <T variant="note" accessibilityRole="alert">Stariji razgovori nisu učitani. Pokušajte ponovo da nastavite.</T> : null}
    <V2Action label={pageError ? 'Pokušajte ponovo' : 'Učitajte starije razgovore'} kind="quiet" onPress={onLoadMore}
      disabled={readDisabled} loading={paging} accessibilityLabel={pageError ? 'Ponovo učitajte starije razgovore' : undefined} />
  </View> : null;

  return <View style={s.screen}>
    {header}
    <FlatList data={shown} keyExtractor={rowKey} renderItem={renderItem}
      ListHeaderComponent={listHeader ?? undefined} ListEmptyComponent={empty ?? undefined} ListFooterComponent={footer ?? undefined}
      contentContainerStyle={[s.content, { paddingBottom: Math.max(0, bottomInset) + layout.zone }]}
      refreshing={items !== null && pull.refreshing} onRefresh={pull.onRefresh}
      keyboardShouldPersistTaps="handled" initialNumToRender={12} />
  </View>;
}

type RowProps = { item: ConversationInboxRow; moment: Trenutak | null; closed: boolean;
  openDisabled: boolean; opening: boolean; unavailable: boolean; failed: boolean; photo?: ReactNode;
  onOpen: (row: ConversationInboxRow) => void };

/** The face of a row, and the whole of its slot: the face stands on the edge of the screen, in line with the control and the bar above it. */
const FACE = 44;

/**
 * The task leads because several group conversations otherwise have the same heading ("Grupa") and one person can have several jobs.
 * Three compact lines preserve the existing density: task and time, last message, then person/group context. The entire text remains
 * in the accessible label when a visual line is clipped. Authoritative private closure remains in the spoken label;
 * group lifecycle is unknown. A row draws no arrow: its full content area opens the conversation.
 */
const ConversationRow = memo(function ConversationRow({ item, moment, closed, openDisabled, opening, unavailable, failed, photo, onOpen }: RowProps) {
  const { stacked } = useLayoutClass();
  const context = conversationTitle(item);
  const preview = conversationPreview(item.lastMessage);
  // Private unread is explicitly unknown in V1, even if an upstream caller accidentally supplies a number.
  const unread = item.kind !== 'AGREEMENT' && item.unreadMessageCount !== null && Number.isSafeInteger(item.unreadMessageCount)
    && item.unreadMessageCount > 0 ? item.unreadMessageCount : null;
  const status = unavailable ? 'Razgovor trenutno nije dostupan.' : failed ? 'Razgovor nije otvoren. Pokušajte ponovo.' : null;
  const stamp = conversationStamp(moment);
  const time = moment ? `${moment.dan}, ${moment.sat}` : null;
  const label = spokenFacts([item.task.title, context, closed ? `${item.kind === 'GROUP' ? 'Razgovor je završen' : item.kind === 'APPLICATION' ? 'Prijava više nije aktivna' : 'Dogovor je zatvoren'}. Samo za čitanje` : null, preview, time,
    unread === null ? null : neprocitanih(unread), status]);
  // V17 keeps only the counterpart below the preview; closure remains spoken.
  // A conversation before a Dogovor says so beside the person, so it is never taken for an agreed collaboration.
  const about = opening ? 'Otvaramo razgovor…' : status ?? (item.kind === 'APPLICATION' ? `${context} · Prijava` : context);
  const aboutLine = stacked && stamp && !opening && !status ? `${stamp} · ${about}` : about;
  const off = unavailable || opening;
  // The face is the one thing of the row's slot: a photo, the person's letters, or the picture of a group. Decoration only: the row speaks.
  const face = <View accessible={false} importantForAccessibility="no-hide-descendants" accessibilityElementsHidden style={s.face}>
    {photo ?? (item.kind === 'GROUP' ? <View style={s.groupFace}><Glyph name="people" size={25} tone="green" /></View> : <Avatar initials={inicijali(item.counterpart?.displayName)} size={FACE} />)}
  </View>;
  return <TimedRow leading={face} slot={FACE} title={item.task.title} titleLines={2} time={stacked ? null : stamp} last disabled={off}
    interactionDisabled={openDisabled}
    onPress={() => { if (!openDisabled) onOpen(item); }} accessibilityLabel={label}
    accessibilityHint={unavailable ? undefined : failed ? 'Pokušajte ponovo da otvorite razgovor.' : 'Otvara razgovor uz ovaj zadatak.'}>
    <View style={s.line}>
      <T variant="note" tone="muted" numberOfLines={1} style={s.grow}>{preview}</T>
      {unread !== null ? <View style={s.unread}><T variant="meta" style={s.unreadText}>{unread.toLocaleString('sr-Latn-RS')}</T></View> : null}
    </View>
    <T variant="meta" tone="muted" numberOfLines={1}>{aboutLine}</T>
  </TimedRow>;
});

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: sys.color.surface },
  // The edge of every screen (20), the first row 8 under the bar, the end of the scroll 32 from the last row; a column on a tablet.
  content: { flexGrow: 1, width: '100%', maxWidth: layout.maxWidth, alignSelf: 'center', paddingHorizontal: layout.gutter, paddingTop: sys.space.sm },
  heading: { gap: layout.group, paddingBottom: sys.space.sm },
  notice: { gap: sys.space.xs },
  // Owner, 26.11.2026: a modern conversation list (as WhatsApp, Viber) - no frame around each row, a hairline that starts after the face.
  conversationCard: { backgroundColor: sys.color.surface, paddingVertical: 2,
    borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: sys.color.line, marginLeft: 0 },
  face: { width: FACE, height: FACE, alignItems: 'center', justifyContent: 'center' },
  groupFace: { width: FACE, height: FACE, borderRadius: sys.radius.pill, backgroundColor: sys.color.wash,
    alignItems: 'center', justifyContent: 'center' },
  line: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm },
  grow: { flex: 1, minWidth: 0 },
  // The count of a group is 20 high, the height of the line it stands in, so a group's row is as tall as any other.
  unread: { minWidth: 20, height: 20, paddingHorizontal: sys.space.xs, borderRadius: sys.radius.pill, backgroundColor: sys.color.ink, alignItems: 'center', justifyContent: 'center' },
  unreadText: { color: sys.color.surface, textAlign: 'center', fontVariant: ['tabular-nums'] },
  loading: { paddingTop: sys.space.sm },
  loadingCard: { minHeight: 86, flexDirection: 'row', alignItems: 'center', gap: sys.space.md },
  footer: { paddingVertical: sys.space.base, gap: sys.space.sm },
});
