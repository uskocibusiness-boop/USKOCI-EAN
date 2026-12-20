const mapping = new Map<string, string>([
  ...[...'абвгдезиклмнопрстуфхцшжчћѓќѕјѐѝ'].map((s, i): [string, string] =>
    [s, 'abvgdeziklmnoprstufhcszccgksjei'[i]!]),
  ['ђ', 'dj'], ['џ', 'dz'], ['љ', 'lj'], ['њ', 'nj'], ['đ', 'dj'],
])

export function fold(value: string): string {
  return value.normalize('NFC').toLowerCase()
    .replace(/[а-яЀ-џđ]/gu, letter => mapping.get(letter) ?? letter)
    .normalize('NFD').replace(/\p{M}/gu, '')
}

/** Same canonical key as private.service_key for every supported script. */
export function key(value: string): string {
  return fold(value).replace(/[^a-z0-9]+/g, ' ').trim()
}

export function isPlain(value: unknown): value is Record<string, unknown> {
  return !!value && typeof value === 'object' && !Array.isArray(value)
}

export function clean(value: unknown, max = 500): value is string {
  return typeof value === 'string' && value.length <= max && !!value.trim()
    && !/[\p{Cc}\p{Cf}<>]/u.test(value)
}
