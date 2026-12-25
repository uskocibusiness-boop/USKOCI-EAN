import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as dates from '../../src/discovery/dates.ts'
import type { Filters } from '../../src/discovery/filters.ts'

const local = createRequire(import.meta.url)
const empty = () => null
const today = '2028-03-02'
type Control = {
  children?: React.ReactNode; testID?: string; label?: string; selected?: boolean
  accessibilityState?: { selected?: boolean }; disabled?: boolean; onPress?(): void
}

function mount() {
  const doc = { nodeType: 9, addEventListener: empty, removeEventListener: empty, activeElement: null, body: null, defaultView: {} }
  doc.defaultView = { document: doc, HTMLIFrameElement: class {} }
  Object.assign(globalThis, { window: doc.defaultView, document: doc, IS_REACT_ACT_ENVIRONMENT: true })
  const root = local('react-dom/client').createRoot({ nodeType: 1, nodeName: 'DIV', tagName: 'DIV', ownerDocument: doc, addEventListener: empty })
  const controls = new Set<Control>()
  function widget(p: Control) {
    React.useLayoutEffect(() => { controls.add(p); return () => { controls.delete(p) } })
    return h(React.Fragment, null, React.Children.toArray(p.children).filter(React.isValidElement))
  }
  const modules: Record<string, unknown> = {
    react: React, 'react/jsx-runtime': local('react/jsx-runtime'),
    'react-native': { View: widget, StyleSheet: { create: (s: unknown) => s } },
    '@/ui/icons': {}, '@/ui/theme': { color: {} }, '@/ui/loading': { Reveal: widget },
    '@/ui/controls': { Chip: widget, T: widget, Touch: widget, LinkButton: widget, IconButton: widget },
    '@/ui/day-number': { DayNumber: empty, CalendarHeading: empty, monthLayout: {} },
    '@/i18n': { useLocale: () => ({ t: String, language: 'sr-Latn' }) },
    '@/auth/account': { useAccount: () => ({ account: { profile: { market: 'RS' } } }) },
    '@/region': { markets: { RS: { timeZone: 'Europe/Belgrade' } }, localDateTime: () => ({ date: today }) },
    './dates.ts': dates,
  }
  const source = readFileSync(new URL('../../src/discovery/calendar.tsx', import.meta.url), 'utf8')
  const code = ts.transpileModule(source, {
    fileName: 'calendar.tsx',
    compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX },
  }).outputText
  const ui = {} as typeof import('../../src/discovery/calendar.tsx')
  new Function('exports', 'require', code)(ui, (key: string) => modules[key])
  const find = (name: string) => [...controls].find(c => c.testID === name || c.label === name || c.children === name)
  const press = (name: string) => act(async () => {
    const c = find(name)
    assert.ok(c?.onPress && !c.disabled, name)
    c.onPress()
  })
  const render = (component: React.ReactNode) => act(async () => root.render(component))
  const close = async () => {
    await act(async () => root.unmount())
    for (const key of ['window', 'document', 'IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis, key)
  }
  return { ...ui, find, press, render, close }
}

test('discovery retains explicit days on close, starts a fresh range on reopen and keeps shortcuts exclusive', async () => {
  const { Dates, find, press, render, close } = mount()
  const initial: Filters = { mode: 'REMOTE', query: 'Proba', order: 'NEW', forMe: false, withPrice: true, day: 'TODAY' }
  const changes: Filters[] = []
  function Tasks() {
    const [filters, set] = React.useState(initial)
    return h(Dates, { filters, update: next => { changes.push(next); set(next) } })
  }
  try {
    await render(h(Tasks))
    assert.ok(find('Danas')?.selected)
    assert.ok(!find('calendar-' + today))
    await press('filter-calendar')
    assert.ok(!find('date-range-selection'))
    assert.ok(find('Prethodni mesec')?.disabled && find('calendar-2028-03-01')?.disabled)
    await press('calendar-' + today)
    assert.deepEqual(changes.at(-1), { ...initial, day: undefined, dates: dates.span(today) })
    await press('filter-calendar')
    assert.ok(!find('calendar-' + today))
    await press('filter-calendar')
    assert.equal(find('calendar-' + today)?.accessibilityState?.selected, true)
    await press('calendar-2028-03-31')
    assert.deepEqual(changes.at(-1)?.dates, dates.span('2028-03-31'))
    await press('Sledeći mesec')
    await press('calendar-2028-04-02')
    assert.deepEqual(changes.at(-1)?.dates, dates.span('2028-03-31', '2028-04-02'))
    assert.equal(find('calendar-2028-04-01')?.accessibilityState?.selected, true)
    for (const [name, day] of [['Sutra', 'TOMORROW'], ['Ovaj vikend', 'WEEKEND'], ['Danas', 'TODAY'], ['Bilo kada', undefined]] as const) {
      await press(name)
      assert.ok(find(name)?.selected && !find('calendar-2028-04-01'))
      assert.deepEqual(changes.at(-1), { ...initial, day, dates: undefined })
    }
  } finally { await close() }
})

test('an agreement range accepts past days, reverse selection, a single day and optional inclusive bounds', async () => {
  const { DateRangePicker, find, press, render, close } = mount()
  let value: dates.DateSpan | undefined
  const onChange = (range: dates.DateSpan) => { value = range }
  const show = (minDate?: string, maxDate?: string) =>
    render(h(DateRangePicker, { value, onChange, today, minDate, maxDate }))
  try {
    await show()
    assert.ok(find('date-range-selection') && find('Bilo kada'))
    await press('calendar-' + today)
    await show()
    assert.deepEqual(value, dates.span(today))
    assert.ok(find('Za period izaberite još jedan datum.'))
    await press('Prethodni mesec')
    await press('calendar-2028-02-28')
    await show()
    assert.deepEqual(value, dates.span('2028-02-28', today))
    assert.equal(find('calendar-2028-02-29')?.accessibilityState?.selected, true)
    assert.ok(!find('Za period izaberite još jedan datum.'))
    await press('calendar-2028-02-12')
    await show()
    assert.deepEqual(value, dates.span('2028-02-12'))
    value = undefined
    await show('2028-02-10', '2028-02-24')
    assert.ok(find('Prethodni mesec')?.disabled && find('Sledeći mesec')?.disabled)
    assert.ok(find('calendar-2028-02-09')?.disabled && find('calendar-2028-02-25')?.disabled)
    await press('calendar-2028-02-10')
    await show('2028-02-10', '2028-02-24')
    assert.deepEqual(value, dates.span('2028-02-10'))
    await press('calendar-2028-02-24')
    await show('2028-02-10', '2028-02-24')
    assert.deepEqual(value, dates.span('2028-02-10', '2028-02-24'))
  } finally { await close() }
})
