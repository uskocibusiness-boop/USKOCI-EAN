import type { Language } from '@/region'

type User = { id: string; user_metadata?: { language?: unknown } }
type Auth = {
  getSession(): Promise<{ data: { session: { user: User } | null }; error: unknown }>
  updateUser(input: { data: { language: Language } }): Promise<{ data: { user: User | null }; error: unknown }>
}

// The accepted profile is authoritative. Auth metadata only selects the
// translation of a transactional email. Never copy other profile fields.
export async function syncMailLanguage(
  auth: Auth, userId: string, language: Language, active: () => boolean,
) {
  try {
    const { data, error } = await auth.getSession()
    const current = data.session?.user
    if (error || !current || current.id !== userId || !active()) return false
    if (current.user_metadata?.language === language) return true
    const result = await auth.updateUser({ data: { language } })
    return !result.error && result.data.user?.id === userId &&
      result.data.user.user_metadata?.language === language
  } catch {
    // Offline. Do not undo an accepted profile change. The next foreground
    // or connectivity event will reconcile an outstanding mismatch.
    return false
  }
}
