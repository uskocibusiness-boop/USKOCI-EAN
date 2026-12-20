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

const cy = Object.fromEntries([...'abcčćdđefghijklmnoprsštuvzž'].map(
  (char, index) => [char, 'абцчћдђефгхијклмнопрсштувзж'[index]],
))
export function cyrillic(value: string): string {
  return value.replace(/dž|lj|nj|[a-zčćšžđ]/gi, (part, index) => {
    if (value.slice(index, index + 3) === 'UTC' || value.slice(index - 1, index + 2) === 'UTC' || value.slice(index - 2, index + 1) === 'UTC') return part
    const out = ({ dž: 'џ', nj: 'њ', lj: 'љ' } as Record<string, string>)[part.toLowerCase()] ?? cy[part.toLowerCase()] ?? part
    return part[0] === part[0]?.toUpperCase() ? out.toUpperCase() : out
  })
}
