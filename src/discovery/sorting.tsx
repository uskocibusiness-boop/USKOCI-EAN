import { StyleSheet, View } from 'react-native'
import { CheckCircleIcon, CircleIcon } from 'phosphor-react-native'
import { useT, type Translator } from '@/i18n'
import { T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import { appliedOrder, areaCenter, type Filters, type Order } from './filters.ts'

export function orderName(order: Order, t: Translator) {
  if (order === 'NEAR') return t('Najbliže prvo')
  if (order === 'CLOSING') return t('Uskoro ističu')
  return t('Najnoviji')
}

export function SortOptions({ filters, choose }: {
  filters: Filters; choose: (order: Order, needsArea: boolean) => void
}) {
  const t = useT()
  const orders: Order[] = ['NEW', 'CLOSING']
  if (filters.mode !== 'REMOTE') orders.push('NEAR')
  const current = appliedOrder(filters)
  return <View style={s.options} accessibilityRole="radiogroup" accessibilityLabel={t('Redosled zadataka')}>
    {orders.map(order => {
      const missing = order === 'NEAR' && !areaCenter(filters.area)
      const checked = current === order
      return <Touch key={order} quiet testID={'sort-' + order} onPress={() => choose(order, missing)}
        style={[s.option,checked && s.checked]} accessibilityRole="radio" accessibilityState={{checked}}>
        <View style={s.text}>
          <T ink={checked ? color.green : color.ink}>{orderName(order,t)}</T>
          {missing && <T muted tone="small">{t('Prvo izaberite mesto.')}</T>}
        </View>
        {checked ? <CheckCircleIcon size={23} color={color.green} weight="fill" /> :
          <CircleIcon size={23} color={color.strongLine} />}
      </Touch>
    })}
    {filters.mode === 'ALL' && appliedOrder(filters) === 'NEAR' &&
      <T tone="detail" muted>{t('Pri izboru po blizini zadaci na daljinu su na kraju liste.')}</T>}
  </View>
}

const s = StyleSheet.create({
  options:{gap:4},
  option:{flexDirection:'row',alignItems:'center',gap:10,minHeight:48,paddingHorizontal:12,paddingVertical:9,borderRadius:15},
  checked:{backgroundColor:color.tint},
  text:{flex:1,gap:2},
})
