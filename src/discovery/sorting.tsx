import { CheckCircleIcon } from 'phosphor-react-native'
import { useT, type Translator } from '@/i18n'
import { Row, T } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { appliedOrder, areaCenter, type Filters, type Order } from './filters.ts'

export function orderName(order: Order, t: Translator) {
  if (order === 'NEAR') return t('Najbliže prvo')
  if (order === 'CLOSING') return t('Uskoro ističu')
  return t('Najnovije prvo')
}

export function SortSheet({ filters, close, apply, choosePlace }: {
  filters: Filters; close: () => void; apply: (filters: Filters) => void; choosePlace: () => void
}) {
  const t = useT()
  const orders: Order[] = ['NEW', 'CLOSING']
  if (filters.mode !== 'REMOTE') orders.push('NEAR')
  return <Sheet visible title={t('Redosled zadataka')} onClose={close}>
    {orders.map(order => {
      const missing = order === 'NEAR' && !areaCenter(filters.area)
      return <Row key={order} label={orderName(order, t)} detail={missing ? t('Prvo izaberite mesto.') : undefined}
        onPress={missing ? choosePlace : () => apply({ ...filters, order })}
        trailing={appliedOrder(filters) === order ? <CheckCircleIcon size={24} color={color.green} weight="fill" /> : null} />
    })}
    {filters.mode === 'ALL' && <T tone="detail" muted>{t('Pri izboru po blizini zadaci na daljinu su na kraju liste.')}</T>}
  </Sheet>
}
