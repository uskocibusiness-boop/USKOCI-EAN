import assert from 'node:assert/strict';
import test from 'node:test';
import { digitalEdition, type VerifiedSubscriptionEvent } from '../../supabase/functions/_shared/billing.ts';

test('The MVP has no paid entitlement or client switch', () => {
  assert.equal(digitalEdition(), 'FREE');
  // @ts-expect-error A client declaration is not a verified server event.
  assert.equal(digitalEdition({ paid: true, verified: true }), 'FREE');
});

test('Store lifecycle, retries and delivery order leave the free edition unchanged', () => {
  for (const source of ['GOOGLE_PLAY_API', 'APP_STORE_SERVER'] as const) {
    for (const environment of ['TEST', 'PRODUCTION'] as const) {
      const base = {
        source, environment, accountId: 'test-account', productId: 'fixture',
        subscriptionRef: 'test-reference', checkedAtMs: 100,
      };
      const events: VerifiedSubscriptionEvent[] = [
        { ...base, eventId: '1', state: 'PENDING', accessUntilMs: null },
        { ...base, eventId: '2', state: 'ACTIVE', accessUntilMs: 200 },
        { ...base, eventId: '3', state: 'GRACE', accessUntilMs: 250 },
        { ...base, eventId: '4', state: 'SUSPENDED', accessUntilMs: null },
        { ...base, eventId: '5', state: 'EXPIRED', accessUntilMs: null },
        { ...base, eventId: '6', state: 'REVOKED', accessUntilMs: null },
      ];
      for (const event of [...events, events[5], events[1]]) {
        const edition: 'FREE' = digitalEdition(event);
        assert.equal(edition, 'FREE');
      }
      // @ts-expect-error A revoked subscription cannot carry a future access window.
      assert.equal(digitalEdition({ ...base, eventId: '7', state: 'REVOKED', accessUntilMs: 500 }), 'FREE');
    }
  }
});
