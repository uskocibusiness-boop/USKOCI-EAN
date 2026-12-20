import { useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { CaretDownIcon, CaretRightIcon, CaretUpIcon, LockSimpleIcon } from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { useRead } from '@/data/requests'
import { Failure } from '@/data/rpc'
import { useLocale, useT } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { formatDate, formatMoney, markets } from '@/region'
import { Art } from '@/ui/art'
import { LinkButton, T, Touch } from '@/ui/controls'
import { Rule, Screen } from '@/ui/page'
import { ListLoading } from '@/ui/loading'
import { color } from '@/ui/theme'
import { earningPage, type Cursor } from './ledger.ts'
import type { Earning, Earnings } from './models.ts'
import { back, Group, Retry } from './shared.tsx'

function Entry({ item }: { item: Earning }) {
  const { t, language } = useLocale()
  const { account } = useAccount()
  const money = formatMoney({ currency: item.currency, minor: item.amount }, language, 'code')
  const date = formatDate(item.doneAt ?? item.createdAt, markets[account.profile.market].timeZone, language)
  return <Touch style={s.item} quiet onPress={() => router.push('/dogovor/' + item.id)}>
    <View style={s.text}>
      <T numberOfLines={2}>{item.title}</T>
      <T tone="small" muted>{date} · {countText('place', item.covers, language)}</T>
      <T tone="action">{item.basis === 'HOURLY' ? t('{amount} po satu po osobi', { amount: money }) : money}</T>
    </View>
    <CaretRightIcon size={19} color={color.secondary} />
  </Touch>
}

function EarningsGroup({ active }: { active: boolean }) {
  const { language, t } = useLocale()
  const focused = useIsFocused()
  const [pages, setPages] = useState<Cursor[]>([])
  const [expanded, expand] = useState(false)
  const result = useRead<Earnings>('agreements.earnings', { active, ...pages.at(-1) }, focused)
  const data = result.data && earningPage(result.data, active)
  const title = active ? t('Aktivni dogovori') : t('Završeni dogovori')
  const next = data?.next
  const Arrow = expanded ? CaretUpIcon : CaretDownIcon
  const previous = () => setPages(current => current.slice(0, -1))
  if (result.isPending) return <Group><T style={s.caption}>{title}</T><ListLoading variant="messages" count={1} /></Group>
  if (!data || result.isError) return <Group>
    <T style={s.caption}>{title}</T>
    <Retry error={result.error ?? new Failure('UNAVAILABLE')} reload={() => void result.refetch()} />
    {pages.length > 0 && <LinkButton label={t('Prethodna strana')} onPress={previous} />}
  </Group>
  return <Group>
    <Touch accessibilityState={{ expanded }} disabled={!data.count && !pages.length} quiet
      testID={active ? 'earnings-active' : 'earnings-completed'} style={s.item} onPress={() => {
        if (expanded) setPages([])
        expand(!expanded)
      }}>
      <View style={s.text}>
        <T muted>{title} · {data.count}</T>
        {data.count === 0 && <T tone="detail">{active ? t('Nemate aktivnih dogovora.') : t('Još nema završenih dogovora.')}</T>}
        {data.totals.map(total => <View key={total.currency} style={s.sum}>
          {total.fixedCount > 0 && <T tone="title" ink={active ? color.ink : color.green} style={s.amount}>
            {formatMoney(total, language, 'code')}
          </T>}
          {total.hourlyCount > 0 && <T tone="detail" muted>{total.currency} · {t('Po satu')} · {total.hourlyCount}</T>}
        </View>)}
      </View>
      {(!!data.count || !!pages.length) && <Arrow color={color.secondary} size={20} />}
    </Touch>
    {expanded && <>
      {data.items.map(item => <View key={item.id}><Rule /><Entry item={item} /></View>)}
      <View style={s.pager}>
        {pages.length > 0 && <LinkButton label={t('Prethodna strana')} onPress={previous} />}
        {next && (pages.length + 1) * 25 < data.count && <LinkButton label={t('Sledeća strana')}
          onPress={() => setPages([...pages, next])} />}
      </View>
    </>}
  </Group>
}

export function EarningsScreen() {
  const t = useT()
  return <Screen title={t('Moja zarada')} onBack={back} wash testID="earnings">
    <View style={s.lead}>
      <Art name="money" size={57} />
      <View style={s.text}>
        <T tone="card">{t('Ugovoreni iznosi')}</T>
        <View style={s.private}>
          <LockSimpleIcon size={15} color={color.secondary} />
          <T muted tone="small" style={{ flexShrink: 1 }}>{t('Vidljivo samo vama')}</T>
        </View>
      </View>
    </View>
    <EarningsGroup active={false} />
    <EarningsGroup active />
    <T tone="detail" muted>{t('Svaka valuta ima svoj zbir. Satnice su prikazane zasebno jer broj sati nije potvrđen.')}</T>
    <T tone="detail" muted>{t('Pregled dogovora ne potvrđuje uplatu.')}</T>
  </Screen>
}

const s = StyleSheet.create({
  lead: { flexDirection: 'row', alignItems: 'center', gap: 13, paddingVertical: 5 },
  private: { flexDirection: 'row', alignItems: 'center', gap: 5 },
  item: { flexDirection: 'row', gap: 12, alignItems: 'center', paddingVertical: 14 },
  text: { flex: 1, gap: 5 },
  amount: { fontVariant: ['tabular-nums'] },
  caption: { paddingTop: 11 },
  sum: { gap: 3 },
  pager: { flexDirection: 'row', flexWrap: 'wrap', columnGap: 16, justifyContent: 'space-between' },
})
