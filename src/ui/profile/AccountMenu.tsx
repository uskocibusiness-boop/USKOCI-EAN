import { useCallback, useRef, type ReactNode } from 'react';
import { StyleSheet, View } from 'react-native';
import { Press } from '../Press';
import { T } from '../Text';
import { ProductSheet } from '../product/ProductSheet';
import { Glyph, type GlyphName } from '../system/Glyph';
import { sys } from '../system/tokens';

export type AccountMenuPath = '/profil' | '/profil/radnik' | '/potrebe' | '/moje-prijave' | '/raspored';
const ENTRIES: readonly { label: string; icon: GlyphName; path: AccountMenuPath }[] = [
  { label: 'Moj profil', icon: 'profile', path: '/profil' },
  { label: 'Radni profil', icon: 'tool', path: '/profil/radnik' },
  { label: 'Moji zadaci', icon: 'tasks', path: '/potrebe' },
  { label: 'Moje prijave', icon: 'send', path: '/moje-prijave' },
  { label: 'Moj raspored', icon: 'calendar', path: '/raspored' },
];

/** One compact menu over the current screen. The existing modal owns Back, outside tap and scrolling. */
export function AccountMenu({ name, photo, error, onSelect, onLogout, onClose }: {
  name: string | null; photo: ReactNode; error?: string | null;
  onSelect: (path: AccountMenuPath) => void; onLogout: () => void; onClose: () => void;
}) {
  const chosen = useRef<(() => void) | null>(null);
  const closed = useCallback(() => {
    const action = chosen.current; chosen.current = null;
    onClose(); action?.();
  }, [onClose]);
  const choose = (action: () => void, dismiss: () => void) => {
    if (chosen.current) return;
    chosen.current = action; dismiss();
  };
  return <ProductSheet title="Meni profila" placement="top-end" onClose={closed} backdropHint="Zatvara meni profila bez izbora.">
    {dismiss => <View style={s.content}>
      <View style={s.identity}>
        {photo}
        <View style={s.copy}><T variant="bodyStrong">{name || 'Vaš nalog'}</T><T variant="note" tone="muted">Vaše aktivnosti</T></View>
      </View>
      {error ? <T variant="note" tone="danger" accessibilityRole="alert">{error}</T> : null}
      <View accessibilityRole="menu">
        {ENTRIES.map(entry => <Press key={entry.path} accessibilityRole="menuitem" accessibilityLabel={entry.label}
          onPress={() => choose(() => onSelect(entry.path), dismiss)} style={s.row}>
          <Glyph name={entry.icon} size={22} /><T variant="bodyStrong" style={s.copy}>{entry.label}</T>
          <Glyph name="caret-right" size={16} tone="muted" />
        </Press>)}
        <View style={s.rule} />
        <Press accessibilityRole="menuitem" accessibilityLabel="Odjavite se" accessibilityHint="Otvara potvrdu odjave."
          onPress={() => choose(onLogout, dismiss)} style={s.row}>
          <Glyph name="logout" size={22} /><T variant="bodyStrong">Odjavite se</T>
        </Press>
      </View>
    </View>}
  </ProductSheet>;
}

const s = StyleSheet.create({
  content: { gap: sys.space.md },
  identity: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md },
  copy: { flex: 1, minWidth: 0, gap: sys.space.xs },
  row: { minHeight: 48, paddingVertical: sys.space.sm, paddingHorizontal: sys.space.xs, flexDirection: 'row', alignItems: 'center', gap: sys.space.md },
  rule: { height: StyleSheet.hairlineWidth, backgroundColor: sys.color.line, marginVertical: sys.space.sm },
});
