import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React from 'react'
import ts from 'typescript'

const local = createRequire(import.meta.url)
const { renderToStaticMarkup } = local('react-dom/server')
type Item = {
  testID?: string; label?: string; accessibilityLabel?: string; children?: React.ReactNode
  wash?: boolean; danger?: boolean; selectable?: boolean; numberOfLines?: number
  onPress?(): void
}

// Use the screen's own rows and handlers. Native widgets record props only.
function page(file: 'settings' | 'privacy', name: string, email?: string) {
  const rows = new Map<string, Item>(), routes: string[] = []
  const empty = () => null
  const wrap = (p: Item) => p.children
  const item = (p: Item) => {
    const key = p.testID ?? p.label ?? p.accessibilityLabel
    // A link may also wrap a read-only Row with the same label.
    if (key && (p.onPress || !rows.has(key))) rows.set(key, p)
    return p.children
  }
  const account = { userId: 'self', markets: [], profile: { name: 'Test', market: 'RS' } }
  const mocks: Record<string, unknown> = {
    react: React, 'react/jsx-runtime': local('react/jsx-runtime'),
    'react-native': { View: wrap, useWindowDimensions: () => ({ width:320,fontScale:2 }), StyleSheet: { create: (s: object) => s }, Platform: { OS: 'android' } },
    'expo-router': { router: { push: (path: string) => routes.push(path) }, useIsFocused: () => true },
    'expo-constants': { default: { expoConfig: {} } },
    '@/auth/account': { useAccount: () => ({ account, session: { user: { email } } }) },
    '@/i18n': { useT: () => String, useLocale: () => ({ t: String, language: 'sr-Latn' }) },
    '@/region': { languageNames: { 'sr-Latn': 'Srpski' }, marketName: () => 'Srbija' },
    '@/data/errors': { explain: empty }, '@/data/requests': { useRead: () => ({ data: [] }) },
    '@/ui/controls': { Row: item, T: item, Touch: item, Notice: empty },
    '@/ui/page': { Screen: (p: Item) => { assert.ok(!p.wash); return p.children }, Rule: empty, Sheet: empty },
    '@/ui/icons': new Proxy({}, { get: () => empty }), '@/ui/theme': { color: {} }, '@/ui/art': { Logo: empty },
    './shared.tsx': { Section: wrap, Portrait: empty, useProfileChange: () => ({}) },
    './logout': { Logout: item }, '@/entry/guide': { SettingsGuide: empty },
    '@/auth/consent': { Document: empty, LanguageSheet: empty }, '@/auth/document-preview': { previewMarket: () => true },
    '@/interview/map-choice': { MapPrivacy: empty }, '@/privacy/ai': { useAiChoice: () => ({}) },
    '@/updates/play-notice': { PlayNotice: empty }, '@/places': { placeAttribution: { source: 'GeoNames', license: 'CC BY 4.0' } },
  }
  const source = readFileSync(new URL('../../src/account/' + file + '.tsx', import.meta.url), 'utf8')
  const code = ts.transpileModule(source, {
    fileName: file + '.tsx', compilerOptions: {
      target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX,
    },
  }).outputText
  const screens: Record<string, React.ComponentType> = {}
  new Function('exports', 'require', code)(screens, (key: string) => mocks[key] ?? {})
  renderToStaticMarkup(React.createElement(screens[name]!))
  return { rows, routes }
}

test('a long login address remains selectable, unchanged and separate from personal data actions', () => {
  const email = 'duga.adresa.za.proveru+nalog@primer-za-proveru.example.invalid'
  const { rows, routes } = page('settings', 'AccountScreen', email)
  const address = rows.get('account-email')
  assert.equal(address?.children, email)
  assert.equal(address?.selectable, true)
  assert.equal(address?.numberOfLines, undefined)
  assert.ok(!page('settings', 'AccountScreen').rows.has('account-email'))
  for (const key of ['Lični podaci, Test', 'Promenite lozinku', 'Aktivne sesije']) rows.get(key)?.onPress?.()
  assert.deepEqual(routes, ['/profil/podaci', '/podesavanja/lozinka', '/podesavanja/pristup'])
  assert.ok(rows.has('account-logout') && rows.get('Brisanje naloga')?.danger)
})

test('settings retain privacy and export routes and the same document actions on both screens', () => {
  const settings = page('settings', 'SettingsScreen')
  for (const key of ['Nalog, Test', 'Obaveštenja', 'Privatnost i bezbednost', 'O aplikaciji']) {
    settings.rows.get(key)?.onPress?.()
  }
  assert.deepEqual(settings.routes, ['/podesavanja/nalog', '/podesavanja/obavestenja',
    '/podesavanja/privatnost', '/podesavanja/o-aplikaciji'])
  const privacy = page('privacy', 'PrivacyScreen')
  for (const key of ['privacy-profile', 'Izvoz podataka', 'privacy-request']) privacy.rows.get(key)?.onPress?.()
  assert.deepEqual(privacy.routes, ['/osoba/self', '/podesavanja/izvoz', '/podrska?topic=PRIVACY'])
  assert.ok(privacy.rows.get('Brisanje naloga')?.danger)
  const about = page('privacy', 'AboutScreen')
  for (const { rows } of [privacy, about]) {
    assert.ok(rows.get('open-terms')?.onPress && rows.get('open-privacy')?.onPress)
  }
  assert.ok(about.rows.get('Pomoć i podrška')?.onPress)
  assert.ok(about.rows.get('CC BY 4.0')?.onPress)
})
