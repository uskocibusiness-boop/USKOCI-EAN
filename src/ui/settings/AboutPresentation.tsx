import { useState } from 'react';
import { StyleSheet, View } from 'react-native';
import { BuildIdentity } from '../BuildIdentity';
import { BrandLockup } from '../entry/BrandAssets';
import { T } from '../Text';
import { Glyph } from '../system/Glyph';
import { FactArt } from '../system/FactArt';
import { sys } from '../system/tokens';
import { SettingsGroup, SettingsRow, SettingsScreen } from './SettingsPresentation';

/** The widest the brand mark is drawn; on a narrower screen it takes the width there is. */
const BRAND_MAX = 232;

/**
 * What USKOČI is, the two ways into its rules, and the build detail support may ask for (UI/UX pass 2026-10-08, F6; composition
 * spec 4.15). The bar already names the screen, so the brand is the mark itself, centred (its own label says "USKOČI"), and one
 * sentence under it; then a section whose two facts are the two things one account can do, as `FactRow`s, and a section of rows that
 * lead on to the rules and to privacy, with the same picture the profile gives them and no second line (a row says a second line only
 * when it is a fact). The sentence about the assistant does not write "AI": in the screen's type its I is one stroke and it read "Al"
 * (owner's phone, 8 Oct 2026). No primary action: nothing here is done.
 * Copy follows the current Product/UX formal-address canon and the owner's official slogan.
 * Presentation only: the route owns the navigation.
 */
export function AboutView({ onBack, onRules, onPrivacy, onHowItWorks }: { onBack: () => void; onRules: () => void; onPrivacy: () => void; onHowItWorks: () => void }) {
  const [brandWidth, setBrandWidth] = useState(BRAND_MAX);
  return <SettingsScreen title="O aplikaciji" onBack={onBack}>
    <View style={s.brand}>
      {/* One focus stop, spoken as the screen's heading "USKOČI": a header role on a plain View is not read at all. */}
      <View accessible accessibilityRole="header" accessibilityLabel="USKOČI" style={s.lockup}
        onLayout={event => { const available = event.nativeEvent.layout.width; if (available > 0) setBrandWidth(Math.min(BRAND_MAX, available)); }}>
        <BrandLockup width={brandWidth} />
      </View>
      <T variant="title" accessibilityLabel="USKOČI — Vaš partner za svaki zadatak." style={s.tagline}>Vaš partner za{'\n'}svaki zadatak</T>
    </View>
    {/* V30: the two things one account can do, side by side, each with its picture. */}
    <View style={s.ways}>
      <Way art="publish" title="Objavi zadatak" note="Kada Vam treba pomoć." />
      <Way art="money" title="Uskoči i zaradi" note="Kada želite da pomognete." />
    </View>
    <T variant="note" tone="muted" style={s.center}>Jedan nalog i zajednička reputacija za obe mogućnosti. Asistent pomaže da sastavite zadatak, a Vi pregledate i potvrđujete.</T>
    <SettingsGroup>
      <SettingsRow label="Kako radi" icon={<Glyph name="info" size={22} tone="ink" />} onPress={onHowItWorks} />
      <SettingsRow label="Pravila i saglasnosti" icon={<Glyph name="tasks" size={22} tone="ink" />} onPress={onRules} />
      <SettingsRow label="Privatnost i podaci" icon={<Glyph name="shield" size={22} tone="ink" />} last onPress={onPrivacy} />
    </SettingsGroup>
    <BuildIdentity />
  </SettingsScreen>;
}

function Way({ art, title, note }: { art: 'publish' | 'money'; title: string; note: string }) {
  return <View accessible accessibilityRole="text" accessibilityLabel={`${title}. ${note}`} style={s.way}>
    <FactArt kind={art} size={56} />
    <T variant="bodyStrong" style={s.center}>{title}</T>
    <T variant="note" tone="muted" style={s.center}>{note}</T>
  </View>;
}

const s = StyleSheet.create({
  brand: { alignItems: 'center', gap: sys.space.base, paddingTop: sys.space.base },
  lockup: { width: '100%', alignItems: 'center' },
  tagline: { textAlign: 'center', color: sys.color.ink },
  ways: { flexDirection: 'row', gap: sys.space.md, paddingTop: sys.space.lg },
  way: { flex: 1, alignItems: 'center', gap: sys.space.xs },
  center: { textAlign: 'center' },
});
