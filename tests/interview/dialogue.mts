import {
  runInterview, type Catalog, type InterviewInput, type InterviewResult, type Role,
} from '../../supabase/functions/_shared/interview/index.ts'
import { markets, type Language, type MarketCode } from '../../supabase/functions/_shared/region/markets.ts'

const locales: Record<Language, MarketCode> = {
  'sr-Latn':'RS','sr-Cyrl':'RS',bs:'BA',hr:'HR',sl:'SI',mk:'MK',sq:'AL',en:'RS',
}

export function context(language: Language, role: Role) {
  const market = locales[language]
  const { timeZone, currency } = markets[market]
  return { language, role, market, currency, timeZone, now:'2026-12-20T08:30:00.000Z' }
}

export function conversation(language: Language, role: Role) {
  let calls = 0
  let prior: InterviewResult | undefined
  const history: NonNullable<InterviewInput['history']> = []
  async function say(text: string, catalog?: Catalog) {
    const reply = await runInterview({
      ...context(language, role), text, catalog, facts: prior?.facts, history: history.slice(-10),
    }, async () => { calls++; throw Error('Synthetic conversation, model disabled') })
    history.push({role:'user',text},{role:'assistant',text:reply.reply})
    prior = reply
    return reply
  }
  return { say, calls: () => calls }
}
