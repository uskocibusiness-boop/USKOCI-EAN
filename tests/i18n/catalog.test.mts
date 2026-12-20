import assert from 'node:assert/strict'
import { readFileSync, readdirSync } from 'node:fs'
import { join, relative } from 'node:path'
import test from 'node:test'
import { fileURLToPath } from 'node:url'
import ts from 'typescript'
import { catalog, sections } from '../../src/i18n/catalog.ts'
import { createTranslator, languages, type TranslationCatalog } from '../../src/region/index.ts'

const root = fileURLToPath(new URL('../../src/', import.meta.url))
const fields = (text: string) => [...text.matchAll(/\{(\w+)\}/g)].map(match => match[1]!).sort()

test('every feature has a single owner per UI key and seven complete translations', () => {
  const owners = new Map<string, string>()
  const expected = languages.filter(language => language !== 'sr-Latn').sort()
  for (const [feature, strings] of Object.entries(sections)) {
    for (const [source, translations] of Object.entries(strings)) {
      assert.ok(!owners.has(source), `Duplicate “${source}” in ${owners.get(source)} and ${feature}`)
      owners.set(source, feature)
      assert.equal(catalog[source], translations)
      assert.deepEqual(Object.keys(translations).sort(), expected, source)
      for (const [language, text] of Object.entries(translations)) {
        assert.ok(text.trim(), `${language} — ${source}`)
        assert.deepEqual(fields(text), fields(source), `${language} — ${source}`)
      }
    }
  }
  assert.equal(owners.size, Object.keys(catalog).length)
  const translator = createTranslator(catalog)
  for (const language of languages) assert.deepEqual(translator.missing(language), [])
})

function literalKeys(node?: ts.Expression): string[] {
  if (!node) return []
  if (ts.isStringLiteralLike(node)) return [node.text]
  if (ts.isParenthesizedExpression(node) || ts.isAsExpression(node) || ts.isSatisfiesExpression(node)) {
    return literalKeys(node.expression)
  }
  if (!ts.isConditionalExpression(node)) return []
  const yes = literalKeys(node.whenTrue)
  const no = literalKeys(node.whenFalse)
  return yes.length && no.length ? [...yes, ...no] : []
}

function valueKeys(node?: ts.Expression): string[] | null {
  if (!node) return []
  if (!ts.isObjectLiteralExpression(node)) return null
  const keys: string[] = []
  for (const entry of node.properties) {
    if (!ts.isPropertyAssignment(entry) && !ts.isShorthandPropertyAssignment(entry)) return null
    if (!ts.isIdentifier(entry.name) && !ts.isStringLiteral(entry.name)) return null
    keys.push(entry.name.text)
  }
  return keys.sort()
}

function inspect(file: string, body: string, dictionary: TranslationCatalog) {
  const source = ts.createSourceFile(file, body, ts.ScriptTarget.Latest, true)
  const issues: string[] = []
  const keys = new Set<string>()
  const translators = new Set(['t'])
  function visit(node: ts.Node) {
    if (ts.isVariableDeclaration(node) && ts.isIdentifier(node.name) && node.initializer
        && ts.isCallExpression(node.initializer) && node.initializer.expression.getText(source) === 'useT') {
      translators.add(node.name.text)
    }
    if (ts.isBindingElement(node) && node.propertyName?.getText(source) === 't') {
      translators.add(node.name.getText(source))
    }
    if (ts.isCallExpression(node)) {
      const callee = node.expression
      const name = ts.isPropertyAccessExpression(callee) ? callee.name.text : callee.getText(source)
      if (translators.has(name) || name === 'translate' || name === 'useT()') {
        const offset = name === 'translate' ? 1 : 0
        const line = source.getLineAndCharacterOfPosition(node.getStart(source)).line + 1
        const where = `${file}:${line}`
        const sources = literalKeys(node.arguments[offset])
        const values = valueKeys(node.arguments[offset + 1])
        if (!sources.length) issues.push(`${where} — use a literal UI key in ${node.getText(source)}`)
        for (const key of sources) {
          keys.add(key)
          if (!Object.hasOwn(dictionary, key)) issues.push(`${where} — missing “${key}”`)
          const expected = [...new Set(fields(key))]
          if (values === null || values.join(',') !== expected.join(',')) {
            issues.push(`${where} — expected { ${expected.join(', ')} } for “${key}”`)
          }
        }
      }
    }
    ts.forEachChild(node, visit)
  }
  visit(source)
  return { keys, issues }
}

test('new UI calls have translations and supply exactly the named values', () => {
  const issues: string[] = []
  const keys = new Set<string>()
  for (const file of readdirSync(root, { recursive: true, withFileTypes: true })) {
    if (!file.isFile() || !/\.tsx?$/.test(file.name) || file.name.endsWith('.d.ts')) continue
    const path = join(file.parentPath, file.name)
    const name = relative(root, path).replaceAll('\\', '/')
    if (name.startsWith('i18n/')) continue
    const result = inspect(name, readFileSync(path, 'utf8'), catalog)
    issues.push(...result.issues)
    for (const key of result.keys) keys.add(key)
  }
  assert.ok(keys.size > 0, 'No UI calls found')
  assert.equal(issues.length, 0, issues.join('\n'))
})

test('the scanner flags missing and dynamic keys and incorrect values even in nested JSX', () => {
  const sample = { 'Za {ime}': {}, Nazad: {} }
  const fixture = [
    'const label = useT()',
    'const view = <Text>{label(open ? "Nazad" : "Dalje")}</Text>',
    't("Za {ime}", { ime: user.name })',
    't("Za {ime}", { name })',
    'translate(language, "Za {ime}")',
    'locale.t(user.name)',
  ].join('\n')
  const { keys, issues } = inspect('example.tsx', fixture, sample)
  assert.deepEqual([...keys], ['Nazad', 'Dalje', 'Za {ime}'])
  assert.deepEqual(issues.map(issue => issue.split(' — ')[0]), [
    'example.tsx:2', 'example.tsx:4', 'example.tsx:5', 'example.tsx:6',
  ])
})
