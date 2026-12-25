import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import type { Preferences } from '../../src/data/models.ts'
import * as logic from '../../src/account/logic.ts'

const local = createRequire(import.meta.url)
const empty = () => null
type Control = {
  children?: React.ReactNode; footer?: React.ReactNode; trailing?: React.ReactNode
  testID?: string; label?: string; title?: string; text?: string; value?: string
  accessibilityLabel?: string; accessibilityRole?: string; accessibilityState?: { checked?: boolean }
  disabled?: boolean; editable?: boolean; loading?: boolean; wash?: boolean
  onPress?(): void | Promise<void>; onChangeText?(text: string): void
}

function mount() {
  const doc = { nodeType: 9, addEventListener: empty, removeEventListener: empty, activeElement: null, body: null, defaultView: {} }
  doc.defaultView = { document: doc, HTMLIFrameElement: class {} }
  Object.assign(globalThis, { window: doc.defaultView, document: doc, IS_REACT_ACT_ENVIRONMENT: true })
  const root = local('react-dom/client').createRoot({ nodeType: 1, nodeName: 'DIV', tagName: 'DIV', ownerDocument: doc, addEventListener: empty })
  const controls = new Set<Control>()
  const mounts = new Map<string, number>()
  function widget(p: Control) {
    React.useLayoutEffect(() => { controls.add(p); return () => { controls.delete(p) } })
    React.useEffect(() => {
      if (p.testID) mounts.set(p.testID, (mounts.get(p.testID) ?? 0) + 1)
    }, [p.testID])
    return h(React.Fragment, null, React.Children.toArray(p.children).filter(React.isValidElement), p.trailing, p.footer)
  }
  const account = { userId: 'fixture', profile: { market: 'RS' }, preferences: {
    messages: true, tasks: true, agreements: true, reminders: false, quietFrom: null, quietUntil: null,
  } as Preferences }
  const saves: Preferences[] = [], previews: string[] = [], choices: boolean[] = []
  const state = { allowed: true, available: true, warning: false, saveOK: false, backs: 0, settings: 0, reads: 0 }
  const action = {
    pending: false, stale: false, error: false,
    clear() { action.error = false },
    reload: async () => account,
    save: async (op: string, values: Preferences) => {
      assert.equal(op, 'account.preferences')
      saves.push(values)
      return state.saveOK
    },
  }
  const device = {
    data: { enabled: true, preview: 'SUMMARY' }, isError: false, isLoading: false,
    refetch: async () => { state.reads++; return device },
  }
  const native = {
    supportsPush: true, pushAvailable: async () => state.available, localPermission: async () => state.allowed,
    deviceWarningKey: (id: string) => ['warning', id],
    chooseDevice: async (id: string, current: () => boolean, enabled: boolean) => {
      assert.equal(id, account.userId)
      assert.ok(current())
      choices.push(enabled)
      device.data.enabled = enabled
      return true
    },
    setPreview: async (id: string, value: string) => {
      assert.equal(id, account.userId)
      previews.push(value)
      device.data.preview = value
    },
  }
  const listeners = new Set<(s: string) => void>()
  const section = { Section: widget, back: () => { state.backs++ }, useProfileChange: () => action, useVisit: () => () => () => true }
  const modules: Record<string, unknown> = {
    react: React, 'react/jsx-runtime': local('react/jsx-runtime'),
    'react-native': {
      View: widget, Switch: widget, ActivityIndicator: empty, useWindowDimensions: () => ({ width: 320, fontScale: 2 }),
      AppState: { addEventListener: (_: string, fn: (s: string) => void) => {
        listeners.add(fn)
        return { remove: () => listeners.delete(fn) }
      } },
      Linking: { openSettings: async () => { state.settings++ } },
    },
    'expo-router': { useIsFocused: () => true, useFocusEffect: (f: React.EffectCallback) => React.useEffect(f, [f]) },
    '@tanstack/react-query': {
      useQueryClient: () => ({ setQueryData: (_key: unknown, value: boolean) => { state.warning = value } }),
      useQuery: ({ queryKey }: {queryKey: string[]}) => queryKey[0] === 'alerts.device' ? device : { data: state.warning },
    },
    '@/auth/account': { useAccount: () => ({ account }) }, '@/data/rpc': { Failure: class extends Error {} },
    '@/data/errors': { explain: (_: unknown, error: boolean) => error ? 'Greška' : undefined },
    '@/i18n': { useT: () => String, useLocale: () => ({ t: String, language: 'sr-Latn' }) }, '@/region': { marketName: () => 'Srbija' },
    '@/ui/page': { Rule: empty, Screen: widget }, '@/ui/theme': { color: {} },
    '@/ui/controls': { Button: widget, LinkButton: widget, Notice: widget, Field: widget, T: widget, Row: widget, Touch: widget },
    '@/ui/icons': { BellIcon: empty, CheckCircleIcon: empty, CircleIcon: empty },
    './logic.ts': logic, './shared.tsx': section, '@/account/shared': section, './native': native,
  }
  function load<T>(fileName: string): T {
    const source = readFileSync(new URL('../../src/' + fileName, import.meta.url), 'utf8')
    const code = ts.transpileModule(source, {
      fileName, compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX },
    }).outputText
    const output = {} as T
    new Function('exports', 'require', code)(output, (key: string) => modules[key])
    return output
  }
  const alerts = load<typeof import('../../src/alerts/device.tsx')>('alerts/device.tsx')
  modules['@/alerts/device'] = alerts
  const { PreferencesScreen } = load<typeof import('../../src/account/preferences.tsx')>('account/preferences.tsx')
  const find = (key: string) => [...controls].find(p => p.testID === key || p.label === key || p.title === key || p.text === key)
  const get = (key: string) => { const p = find(key); assert.ok(p, key); return p }
  const press = async (key: string) => act(async () => {
    const p = get(key)
    assert.ok(p.onPress && !p.disabled && !p.loading, key)
    await p.onPress()
  })
  const render = async (compact = false) => act(async () => {
    root.render(compact ? h(alerts.DeviceAlerts, { compact }) : h(PreferencesScreen))
  })
  const close = async () => {
    await act(async () => root.unmount())
    for (const key of ['window', 'document', 'IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis, key)
  }
  return { account, action, device, state, native, saves, previews, choices, listeners, mounts, find, get, press, render, close }
}

test('account toggles keep their draft and field instances across validation, phone changes and conflicts', async () => {
  const { account, state, action, saves, get, find, mounts, press, render, close } = mount()
  try {
    await render()
    assert.ok(!get('notification-preferences').wash)
    assert.ok(!find('preferences-save'))
    for (const key of ['messages', 'tasks', 'agreements', 'reminders'] as const) {
      const id = 'preference-' + key
      assert.equal(get(id).accessibilityRole, 'switch')
      await press(id)
      assert.equal(get(id).accessibilityState?.checked, !account.preferences[key])
      assert.equal(get('preferences-save').disabled, false)
      await press(id)
      assert.ok(!find('preferences-save'))
    }
    await press('preferences-quiet')
    assert.equal(get('preferences-from').value, '22:00')
    assert.equal(get('preferences-until').value, '07:00')
    const type = async (value: string) => act(async () => get('preferences-from').onChangeText!(value))
    await type('0700')
    assert.equal(get('preferences-save').disabled, true)
    await type('2345')
    assert.equal(get('preferences-from').value, '23:45')
    await press('push-preview-PLACE')
    assert.equal(get('preferences-from').value, '23:45')
    assert.equal(saves.length, 0)
    await press('preferences-save')
    assert.deepEqual(saves, [{ ...account.preferences, quietFrom: '23:45', quietUntil: '07:00' }])
    assert.equal(state.backs, 0)
    action.error = true
    await render()
    assert.ok(get('Greška') && get('preferences-save'))
    action.pending = true
    await render()
    assert.ok(get('preferences-save').loading && get('preferences-quiet').disabled)
    assert.equal(get('preferences-from').editable, false)
    action.pending = false
    account.preferences = { ...account.preferences, tasks: false }
    await render()
    assert.ok(!find('preferences-save'))
    assert.ok(get('preference-tasks').disabled)
    assert.equal(mounts.get('preferences-from'), 1)
    assert.equal(mounts.get('preference-agreements'), 1)
    assert.equal(mounts.get('preferences-quiet'), 1)
    await press('Učitajte sačuvane podatke')
    assert.ok(!find('preferences-quiet')?.accessibilityState?.checked)
    assert.ok(!find('preferences-from'))
    action.error = false
    await render()
    assert.ok(!find('preferences-save'))
    state.saveOK = true
    await press('preference-messages')
    await press('preferences-save')
    assert.equal(state.backs, 1)
  } finally { await close() }
})

test('lock screen rows use a single immediate phone choice and respect permission and compact mode', async () => {
  const { device, state, native, previews, saves, choices, listeners, get, find, press, render, close } = mount()
  const refresh = async () => act(async () => listeners.forEach(fn => fn('active')))
  try {
    await render()
    assert.ok(get('Ovaj telefon'))
    for (const value of ['SUMMARY', 'TASK', 'PLACE']) {
      const key = 'push-preview-' + value
      assert.equal(get(key).accessibilityRole, 'radio')
      assert.equal(get(key).accessibilityState?.checked, value === 'SUMMARY')
    }
    await press('push-preview-SUMMARY')
    await press('push-preview-TASK')
    await press('push-preview-PLACE')
    assert.deepEqual(previews, ['TASK', 'PLACE'])
    assert.equal(get('push-preview-PLACE').accessibilityState?.checked, true)
    assert.equal(get('push-preview-TASK').accessibilityState?.checked, false)
    assert.ok(!find('preferences-save'))
    await press('push-device')
    assert.ok(!find('push-preview-PLACE'))
    await press('push-device')
    assert.deepEqual(choices, [false, true])
    state.allowed = false
    await refresh()
    assert.ok(!find('push-preview-SUMMARY'))
    await press('Otvorite podešavanja telefona')
    assert.equal(state.settings, 1)
    state.allowed = true
    await refresh()
    assert.ok(find('push-preview-PLACE'))
    native.setPreview = async () => { throw new Error('offline') }
    await press('push-preview-TASK')
    assert.ok(find('Promena nije sačuvana. Pokušajte ponovo.'))
    assert.ok(get('push-preview-PLACE').accessibilityState?.checked)
    device.isError = true
    await render()
    assert.ok(!find('push-preview-SUMMARY'))
    const prior = state.reads
    await press('push-device')
    assert.equal(state.reads, prior + 1)
    device.isError = false
    await render(true)
    assert.ok(!find('push-device') && !find('push-preview-PLACE') && !find('Uključite na ovom telefonu'))
    device.data.enabled = false
    await render(true)
    assert.ok(find('Uključite na ovom telefonu'))
    assert.ok(!find('push-preview-TASK'))
    state.available = false
    await refresh()
    assert.ok(!find('Uključite na ovom telefonu'))
    await render()
    assert.ok(get('Ovaj telefon'))
    assert.ok(!find('push-device') && !find('push-preview-SUMMARY') && !find('preferences-save'))
    assert.equal(saves.length, 0)
  } finally { await close() }
})

test('a pending preview blocks adjacent presses and a late result cannot change the next screen', async () => {
  const { device, state, native, previews, choices, saves, get, find, render, close, listeners } = mount()
  let finish!: () => void
  const wait = new Promise<void>(resolve => { finish = resolve })
  native.setPreview = async (_id, value) => { previews.push(value); await wait }
  try {
    await render()
    const first = get('push-preview-TASK')
    const other = get('push-preview-PLACE')
    const disable = get('push-device')
    await act(async () => { first.onPress!(); other.onPress!(); disable.onPress!() })
    assert.deepEqual(previews, ['TASK'])
    assert.deepEqual(choices, [])
    assert.ok(get('push-preview-PLACE').disabled && get('push-device').disabled)
    assert.equal(get('push-preview-SUMMARY').accessibilityState?.checked, true)
    assert.equal(device.data.preview, 'SUMMARY')
    assert.ok(!find('preferences-save'))
    await render(true)
    assert.equal(listeners.size, 1)
    assert.ok(!find('push-preview-TASK'))
    const prior = state.reads
    state.warning = true
    await act(async () => finish())
    assert.equal(state.reads, prior)
    assert.equal(state.warning, true)
    assert.equal(saves.length, 0)
    assert.equal(state.backs, 0)
  } finally { finish(); await close() }
})
