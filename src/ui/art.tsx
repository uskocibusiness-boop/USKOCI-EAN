import { memo, useCallback, useEffect, useRef } from 'react'
import { View, type ViewInstance } from 'react-native'
import { Image } from 'expo-image'
import { useLogoTarget } from '@/entry/intro'

export const art = {
  publish: require('../../assets/art/publish.webp'),
  money: require('../../assets/art/money.webp'),
  map: require('../../assets/art/map.webp'),
  remote: require('../../assets/art/remote.webp'),
  calendar: require('../../assets/art/calendar.webp'),
  clock: require('../../assets/art/clock.webp'),
  people: require('../../assets/art/people.webp'),
  compactPeople: require('../../assets/art/people-small.webp'),
  startPin: require('../../assets/art/start-pin.png'),
  endPin: require('../../assets/art/end-pin.png'),
  pin: require('../../assets/art/task.png'),
  selected: require('../../assets/art/task-selected.png'),
  cluster: require('../../assets/art/cluster.png'),
  location: require('../../assets/art/location.png'),
  tasks: require('../../assets/art/tasks.webp'),
  cancelTask: require('../../assets/art/cancel-task.webp'),
  overview: require('../../assets/art/overview.webp'),
  order: require('../../assets/art/order.webp'),
  savedSearch: require('../../assets/art/saved-search.webp'),
  applications: require('../../assets/art/applications.webp'),
  agreements: require('../../assets/art/agreements.webp'),
  chat: require('../../assets/art/chat.webp'),
  workProfile: require('../../assets/art/work-profile.webp'),
  resume: require('../../assets/art/resume.webp'),
  document: require('../../assets/art/document.webp'),
  exportData: require('../../assets/art/export.webp'),
  camera: require('../../assets/art/camera.webp'),
  rating: require('../../assets/art/rating.webp'),
  support: require('../../assets/art/support.webp'),
  symbol: require('../../assets/brand/symbol.png'),
  logo: require('../../assets/brand/intro/full.webp'),
}
export type Subject = keyof typeof art
export const Art = memo(function Art({ name, size = 26 }: { name: Subject; size?: number }) {
  return <Image source={art[name === 'people' && size <= 28 ? 'compactPeople' : name]} accessible={false}
    style={{ width: size, height: size, flexShrink: 0 }} contentFit="contain" transition={0} cachePolicy="memory" />
})

export function Logo({ width, target = false }: { width: number; target?: boolean }) {
  const ref = useRef<ViewInstance>(null)
  const publish = useLogoTarget()
  const measure = useCallback(() => {
    const node = ref.current
    if (target) node?.measureInWindow((left, top, width) => {
      if (ref.current === node && width > 0) publish({ left, top, width })
    })
  }, [target, publish])
  useEffect(() => () => { if (target) publish(null) }, [publish, target])
  return <View ref={ref} collapsable={false} onLayout={measure} style={{ width, aspectRatio: 2322 / 724 }}
    accessible accessibilityRole="image" accessibilityLabel="USKOČI">
    <Image source={art.logo} contentFit="contain" style={{ flex: 1 }} transition={0} />
  </View>
}
