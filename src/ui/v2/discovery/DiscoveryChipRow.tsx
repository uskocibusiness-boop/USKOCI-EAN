import { ScrollView, StyleSheet, View } from 'react-native';
import { Press } from '../../Press';
import { T } from '../../Text';
import { Glyph } from '../../system/Glyph';
import { FactArt } from '../../system/FactArt';
import { useLayoutClass } from '../../system/textScale';
import { sys } from '../../system/tokens';

/**
 * A capsule that is one existing choice, toggled at once, without opening anything. `removable` is for one that is on and has a ✕ of its
 * own to take it away ("Nisu na mapi ✕", a time that has no capsule of its own); a plain one that is on has a tick.
 */
export type QuickChip = { key: string; label: string; selected: boolean; onPress: () => void; removable?: boolean; hint?: string };

/** Which tasks the list is about: every open task, or only the ones that match the person's own work profile. */
export type ScopeKey = 'all' | 'forMe';
/** The one word of the scope that is a capsule: on, the list is about the tasks that fit the person's own work profile. */
// O-05: one name, "Za mene", everywhere (Početna's section and this capsule).
export const FOR_ME = 'Za mene';

/** V17's original map/globe subjects control the two independent work scopes.
 * The same `any`/`onsite`/`remote` authority supplies their checked state and callbacks.
 */
export function DiscoveryModeRow({ chips }: { chips: readonly QuickChip[] }) {
  const { stacked } = useLayoutClass();
  return <View testID="discovery-work-modes" accessibilityLabel="Načini rada, možete uključiti oba" style={s.modes}>
    {chips.map(chip => <Press key={chip.key} accessibilityRole="button" accessibilityLabel={chip.label}
      accessibilityHint={chip.hint} accessibilityState={{ selected: chip.selected }} hitSlop={0}
      scaleTo={sys.motion.scale.button} onPress={chip.onPress} style={[s.mode, stacked && s.modeStacked, chip.selected && s.modeOn]}>
      <View style={s.modeArt} pointerEvents="none" accessible={false}>
        <FactArt kind={chip.key === 'where:onsite' ? 'map' : 'remote'} size={chip.key === 'where:onsite' ? 32 : 28} cut="art" />
        {chip.selected ? <View style={s.modeCheck}><Glyph name="check" size={10} tone="onGreen" /></View> : null}
      </View>
      <T variant="meta" style={[s.modeText, stacked && s.modeTextStacked]}>{chip.label}</T>
    </Press>)}
  </View>;
}

/** Shared quick criteria remain in their own measured rail below the map/globe scope controls.
 * This same rail also renders applied filters elsewhere; it owns no business state.
 */
export function DiscoveryChipRow({ scope = 'all', onScope, chips, testID = 'discovery-chips' }: {
  scope?: ScopeKey; onScope?: (scope: ScopeKey) => void;
  chips: readonly QuickChip[];
  testID?: string;
}) {
  return <ScrollView testID={testID} horizontal showsHorizontalScrollIndicator={false} keyboardShouldPersistTaps="handled"
    accessibilityLabel="Brzi filteri" style={s.rail} contentContainerStyle={s.chips}>
    {onScope ? <Capsule testID="chip-for-me" label={FOR_ME} selected={scope === 'forMe'} hint="Zadaci koji odgovaraju Vašem radnom profilu."
      onPress={() => onScope(scope === 'forMe' ? 'all' : 'forMe')} /> : null}
    {chips.map(chip => <Capsule key={chip.key} label={chip.label} selected={chip.selected} removable={chip.removable} hint={chip.hint} onPress={chip.onPress} />)}
  </ScrollView>;
}

/** A quiet capsule inside a full touch target; selection has both color and a mark. */
function Capsule({ label, selected, removable = false, hint, testID, onPress }: {
  label: string; selected: boolean; removable?: boolean; hint?: string; testID?: string; onPress: () => void;
}) {
  return <Press testID={testID} accessibilityRole="button" accessibilityLabel={label} accessibilityHint={hint} accessibilityState={{ selected }} scaleTo={sys.motion.scale.button} hitSlop={0} onPress={onPress}
    style={s.touch}>
    <View style={[s.chip, selected && s.chipOn]}>
    {selected && !removable ? <Glyph name="check" size={16} tone="ink" /> : null}
    <T variant="meta" style={[s.chipText, selected && s.chipTextOn]} numberOfLines={1}>{label}</T>
    {selected && removable ? <Glyph name="close" size={16} tone="ink" /> : null}
    </View>
  </Press>;
}

const s = StyleSheet.create({
  modes: { flexDirection: 'row', gap: sys.space.sm, flex: 1, minWidth: 0 },
  mode: { flex: 1, minWidth: 0, minHeight: 52, flexDirection: 'row', alignItems: 'center', justifyContent: 'center',
    gap: 6, paddingHorizontal: sys.space.sm, paddingVertical: sys.space.sm, borderRadius: sys.radius.pill,
    borderWidth: 1, borderColor: sys.color.line, backgroundColor: sys.color.surface,
    shadowColor: sys.color.ink, shadowOpacity: 0.08, shadowRadius: 4, shadowOffset: { width: 0, height: 2 }, elevation: 3 },
  modeStacked: { flexDirection: 'column', borderRadius: sys.radius.control },
  modeOn: { borderColor: sys.color.green, backgroundColor: sys.color.surface },
  modeArt: { width: 32, height: 32, alignItems: 'center', justifyContent: 'center', flexShrink: 0 },
  modeCheck: { position: 'absolute', right: -1, bottom: -1, width: 14, height: 14, borderRadius: 7, borderWidth: 1.5,
    borderColor: sys.color.surface, backgroundColor: sys.color.green, alignItems: 'center', justifyContent: 'center' },
  modeText: { flexShrink: 1, minWidth: 0, color: sys.color.ink, fontWeight: '600' },
  modeTextStacked: { textAlign: 'center' },
  rail: { flexGrow: 0, alignSelf: 'stretch' },
  chips: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm, paddingHorizontal: sys.space.base },
  touch: { minHeight: sys.touch.min, minWidth: sys.touch.min, justifyContent: 'center' },
  chip: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm, minHeight: 36, paddingVertical: sys.space.sm, paddingHorizontal: sys.space.md, borderRadius: sys.radius.pill,
    borderWidth: 1, borderColor: sys.color.line, backgroundColor: sys.color.surface,
    shadowColor: sys.color.ink, shadowOpacity: 0.08, shadowRadius: 4, shadowOffset: { width: 0, height: 2 }, elevation: 3 },
  chipOn: { backgroundColor: sys.color.greenSoft, borderColor: sys.color.green },
  chipText: { fontWeight: '500', color: sys.color.ink },
  chipTextOn: { fontWeight: '600' },
});
