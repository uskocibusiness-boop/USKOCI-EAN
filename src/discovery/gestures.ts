import { createContext, useCallback, useContext } from 'react'
import {
  ANIMATION_STATUS, GESTURE_SOURCE, SCROLLABLE_STATUS, useBottomSheetInternal,
  useGestureEventsHandlersDefault, useScrollEventsHandlersDefault,
  type GestureEventHandlerCallbackType, type GestureEventsHandlersHookType,
  type ScrollEventHandlerCallbackType, type ScrollEventsHandlersHookType,
} from '@gorhom/bottom-sheet'
import { State } from 'react-native-gesture-handler'
import { scheduleOnRN } from 'react-native-worklets'
import { useAnimatedReaction, useSharedValue, type DerivedValue, type SharedValue } from 'react-native-reanimated'
import { pullDestination, settledLevel, startsOnGrip, type quickLayout } from './navigation.ts'

export const ListMotion = createContext<{
  layout: DerivedValue<ReturnType<typeof quickLayout>>
  offset: SharedValue<number>
  height: number
  settled: (level: 0 | 1 | 2) => void
} | null>(null)

// Gorhom owns the hand-off between the native list and the sheet. Android
// can coalesce the last scroll into an end-drag or momentum callback. Mirror
// each native boundary on the UI thread, after Gorhom has chosen its lock.
export const useListScroll: ScrollEventsHandlersHookType = (ref, nativeOffset) => {
  const offset = useContext(ListMotion)?.offset
  const { animatedScrollableStatus } = useBottomSheetInternal()
  const handlers = useScrollEventsHandlersDefault(ref, nativeOffset)
  const mirror = (delegate?:ScrollEventHandlerCallbackType):ScrollEventHandlerCallbackType =>
    (event,context) => {
      'worklet'
      delegate?.(event,context)
      const locked=animatedScrollableStatus.get()===SCROLLABLE_STATUS.LOCKED
      const lock=context as {shouldLockInitialPosition?:boolean; initialContentOffsetY?:number}
      const y=locked ? (lock.shouldLockInitialPosition ? lock.initialContentOffsetY ?? 0 : 0) : event.contentOffset.y
      offset?.set(Math.max(0,y))
    }
  return {
    handleOnScroll: mirror(handlers.handleOnScroll),
    handleOnBeginDrag: mirror(handlers.handleOnBeginDrag),
    handleOnEndDrag: mirror(handlers.handleOnEndDrag),
    handleOnMomentumBegin: mirror(handlers.handleOnMomentumBegin),
    handleOnMomentumEnd: mirror(handlers.handleOnMomentumEnd),
  }
}

// Preserve native movement, momentum and snap bookkeeping. Adjust only the
// release destination when the sheet itself has actually left the top.
export const useSheetPan: GestureEventsHandlersHookType = () => {
  const { animatedDetentsState, animatedPosition, animatedScrollableState, animatedAnimationState,
    animatedContentGestureState, animatedHandleGestureState } = useBottomSheetInternal()
  const start = useSharedValue(0)
  const grip = useContext(ListMotion)
  const onGrip = useSharedValue(false)
  const settled = grip?.settled
  const reported = useSharedValue(-1)
  useAnimatedReaction(() => {
    const content = animatedContentGestureState.get()
    const handle = animatedHandleGestureState.get()
    const busy = content === State.ACTIVE || content === State.BEGAN ||
      handle === State.ACTIVE || handle === State.BEGAN ||
      animatedAnimationState.get().status === ANIMATION_STATUS.RUNNING
    return settledLevel(animatedPosition.get(), animatedDetentsState.get().detents, busy)
  }, level => {
    if (!settled || level === -1 || reported.get() === level) return
    reported.set(level)
    scheduleOnRN(settled, level)
  })

  const handlers = useGestureEventsHandlersDefault()
  const { handleOnStart: begin, handleOnChange: move, handleOnEnd: end } = handlers
  const handleOnStart = useCallback<GestureEventHandlerCallbackType>((source, event) => {
    'worklet'
    const hit = !!grip && startsOnGrip(event.y, event.translationY, grip.layout.get().summary, grip.height)
    onGrip.set(hit)
    begin(hit ? GESTURE_SOURCE.HANDLE : source, event)
    start.set(animatedPosition.get())
  }, [animatedPosition, begin, grip, onGrip, start])
  const handleOnChange = useCallback<GestureEventHandlerCallbackType>((source, event) => {
    'worklet'
    move(onGrip.get() ? GESTURE_SOURCE.HANDLE : source, event)
  }, [move, onGrip])
  const handleOnEnd = useCallback<GestureEventHandlerCallbackType>((source, event) => {
    'worklet'
    const origin = onGrip.get() ? GESTURE_SOURCE.HANDLE : source
    const stops = animatedDetentsState.get().detents
    const target = stops && pullDestination(start.get(), animatedPosition.get(), event.velocityY, stops)
    if (target === undefined) return end(origin, event)
    // The default snap subtracts the offset consumed by the scroll view.
    const spent = origin === GESTURE_SOURCE.CONTENT ? Math.max(0, animatedScrollableState.get().contentOffsetY) : 0
    end(origin, { ...event, translationY: target - start.get() + spent, velocityY: 0 })
  }, [animatedDetentsState, animatedPosition, animatedScrollableState, end, onGrip, start])
  return { ...handlers, handleOnStart, handleOnChange, handleOnEnd }
}
