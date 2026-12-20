import type { Channel } from './confirmation.ts'

export type Provider = 'google' | 'apple'
export type Connections = Partial<Record<Provider,boolean>>

// Owners can inspect the two planned buttons in the lab. Only configured
// providers are offered to public builds. No extra fetch on launch.
export function providerOptions(target:Channel, enabled:Connections={}) {
  const list:Provider[]=['google','apple']
  return target==='local' || target==='staging' ? list : list.filter(id=>enabled[id]===true)
}
