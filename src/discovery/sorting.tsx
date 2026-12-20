import { CheckCircleIcon } from 'phosphor-react-native'
import { useT, type Translator } from '@/i18n'
import { Row, T } from '@/ui/controls'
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
  return <>
    {orders.map(order => {
      const missing = order === 'NEAR' && !areaCenter(filters.area)
      return <Row key={order} label={orderName(order, t)} detail={missing ? t('Prvo izaberite mesto.') : undefined}
        testID={'sort-' + order} onPress={() => choose(order, missing)}
        trailing={appliedOrder(filters) === order ? <CheckCircleIcon size={24} color={color.green} weight="fill" /> : null} />
    })}
    {filters.mode === 'ALL' && appliedOrder(filters) === 'NEAR' &&
      <T tone="detail" muted>{t('Pri izboru po blizini zadaci na daljinu su na kraju liste.')}</T>}
  </>
}
