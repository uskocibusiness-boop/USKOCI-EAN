import { useState } from 'react'
import { Keyboard, Linking } from 'react-native'
import { useLocale } from '@/i18n'
import { Button, LinkButton, T } from '@/ui/controls'
import { Sheet } from '@/ui/page'

const supportEmail = 'podrska@uskoci.rs'

// A private support conversation requires a ready account. Show the address
// first so a mail app is optional and no sign-in fields leave the form.
export function AccessHelp({ disabled }: { disabled?: boolean }) {
  const { t } = useLocale()
  const [state, setState] = useState<'closed' | 'ready' | 'opening' | 'failed'>('closed')
  const title = t('Pomoć pri prijavi')
  async function write() {
    setState('opening')
    try {
      await Linking.openURL('mailto:' + supportEmail)
      setState(current => current === 'opening' ? 'ready' : current)
    } catch {
      setState(current => current === 'opening' ? 'failed' : current)
    }
  }
  return <>
    <LinkButton testID="access-help" label={title} disabled={disabled} style={{ alignSelf: 'center' }}
      textStyle={{ fontSize: 15, textAlign: 'center' }}
      onPress={() => { Keyboard.dismiss(); setState('ready') }} />
    <Sheet title={title} visible={state !== 'closed'} onClose={() => setState('closed')} keyboard>
      <T>{t('Ukratko opišite problem. Ne šaljite lozinku ni kod.')}</T>
      <T tone="detail" testID="access-help-address" selectable numberOfLines={1}
        adjustsFontSizeToFit minimumFontScale={.7} maxFontSizeMultiplier={2}>{supportEmail}</T>
      {state === 'failed' && <T accessibilityRole="alert" tone="small" muted>
        {t('Nije moguće otvoriti vezu. Možete da kopirate adresu.')}
      </T>}
      <Button testID="access-help-write" label={t('Pišite podršci')} loading={state === 'opening'}
        onPress={() => void write()} />
    </Sheet>
  </>
}
