

export function ex04TestPageLimit(raw: unknown = process.env.EXPO_PUBLIC_EX04_TEST_PAGE_LIMIT): number | undefined {
  if (typeof raw !== 'string' || !/^(?:10|[1-9])$/.test(raw)) return undefined;
  return Number(raw);
}

export function ex04TestCandidatesPageLimit(raw: unknown = process.env.EXPO_PUBLIC_EX04_TEST_PAGE_LIMIT): number | undefined {
  const value = ex04TestPageLimit(raw);
  return value === undefined ? undefined : Math.max(1, value - 1);
}
