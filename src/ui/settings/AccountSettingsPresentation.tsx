import type { ReactNode } from 'react';
import { View, StyleSheet } from 'react-native';
import { Press } from '../Press';
import { T } from '../Text';
import { Glyph } from '../system/Glyph';
import type { GlyphName } from '../system/Glyph';
import { Screen } from '../system/Screen';
import { sys } from '../system/tokens';
import { AccountHeader } from '../profile/AccountHeader';
import type { ProfileHubPath } from '../profile/ProfileHubPresentation';

/** Figma 2:144: compact account groups. Existing destinations and route admission stay intact. */
export function AccountSettings({ busy, section = 'overview', open, onBack }: {
  busy: boolean; section?: 'overview' | 'account';
  open: (path: ProfileHubPath) => void; onBack: () => void;
}) {
  // V30 (owner, 15.12.2026): functional rows carry quiet flat symbols; 3D pictures stay for content.
  const row = (label: string, art: GlyphName, path: ProfileHubPath, detail?: string) =>
    <AccountRow label={label} detail={detail} disabled={busy} art={art} onPress={() => open(path)} />;
  return <Screen kind="detail" background="wash" contentStyle={s.content}
    header={<AccountHeader title={section === 'account' ? 'Nalog' : 'Podešavanja'} onBack={onBack} disabled={busy} />}>
    {section === 'account' ? <AccountGroup>
      {row('Lični podaci', 'profile', '/profil/podaci', 'Ime i fotografija')}
      {row('Pristup nalogu', 'lock', '/profil/lozinka', 'Email za prijavu i promena lozinke')}
    </AccountGroup> : <AccountGroup>
      {row('Nalog', 'profile', '/profil/nalog', 'Lični podaci i pristup')}
      {row('Obaveštenja', 'notifications', '/profil/obavestenja', 'Izaberite šta želite da primate')}
      {row('Privatnost i bezbednost', 'shield', '/profil/privatnost', 'Vaši podaci i blokirane osobe')}
      {row('Pomoć i podrška', 'support', '/podrska', 'Pitanja, problemi i Vaši zahtevi')}
      {row('O aplikaciji', 'info', '/profil/o-aplikaciji', 'Kako radi i pravna dokumenta')}
    </AccountGroup>}
  </Screen>;
}

function AccountGroup({ title, children }: { title?: string; children: ReactNode }) {
  return <View style={s.group}>
    {title ? <T accessibilityRole="header" tone="muted" style={s.groupTitle}>{title}</T> : null}
    <View style={s.panel}>{children}</View>
  </View>;
}

/** The whole row is one target; the leading symbol names its subject and the
 * trailing caret consistently tells the user that another screen opens. */
function AccountRow({ label, detail, art, disabled, onPress }: {
  label: string; detail?: string; art: GlyphName; disabled: boolean; onPress: () => void;
}) {
  return <Press accessibilityRole="button" accessibilityLabel={label} accessibilityHint={detail}
    accessibilityState={{ disabled }} disabled={disabled} onPress={onPress}
    scaleTo={sys.motion.scale.row} style={s.row}>
    <View style={s.iconWell}><Glyph name={art} size={22} tone={disabled ? 'muted' : 'ink'} /></View>
    <View style={s.copy}>
      <T tone={disabled ? 'muted' : 'ink'} style={s.title}>{label}</T>
      {detail ? <T tone="muted" style={s.detail}>{detail}</T> : null}
    </View>
    <Glyph name="caret-right" size={16} tone="muted" />
  </Press>;
}

const s = StyleSheet.create({
  content: { gap: 20 },
  group: { gap: 4 },
  groupTitle: { fontSize: 15, lineHeight: 20, fontWeight: '600', paddingHorizontal: 4 },
  panel: { padding: 4, borderRadius: 24, backgroundColor: sys.color.surface },
  row: { padding: 12, minHeight: 48, borderRadius: 20, flexDirection: 'row', alignItems: 'center', gap: 12 },
  iconWell: { width: 36, height: 36, borderRadius: 12, alignItems: 'center', justifyContent: 'center', flexShrink: 0 },
  copy: { flex: 1, minWidth: 0, gap: 4 },
  title: { fontSize: 15, lineHeight: 20, fontWeight: '600', letterSpacing: 0, flexShrink: 1 },
  detail: { fontSize: 13, lineHeight: 18, fontWeight: '400', letterSpacing: 0 },
});
