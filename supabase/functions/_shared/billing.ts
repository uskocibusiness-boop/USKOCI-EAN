// Only a server adapter may construct this after verifying the store, app, product and account.
// Internal references only. Raw purchase tokens and signed payloads stay with the adapter.
export type VerifiedSubscriptionEvent = Readonly<{
  source: 'GOOGLE_PLAY_API' | 'APP_STORE_SERVER';
  environment: 'TEST' | 'PRODUCTION';
  eventId: string;
  accountId: string;
  subscriptionRef: string;
  productId: string;
  checkedAtMs: number;
} & (
  | { state: 'ACTIVE' | 'GRACE'; accessUntilMs: number }
  | { state: 'PENDING' | 'SUSPENDED' | 'EXPIRED' | 'REVOKED'; accessUntilMs: null }
)>;

// The MVP has no paid entitlements, even if a store reports an active subscription.
export function digitalEdition(_verified?: VerifiedSubscriptionEvent): 'FREE' {
  return 'FREE';
}
