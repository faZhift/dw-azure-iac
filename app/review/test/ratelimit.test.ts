// Per-address rate limits (src/ratelimit.ts; showcase design section 7):
// a fake clock, so the refill is exact. IPv6 documentation addresses only.

import assert from 'node:assert/strict';
import { test } from 'node:test';

import { RateLimiter } from '../src/ratelimit.ts';

test('an address gets its budget, then 429 with a wait, then refills', () => {
  let now = 0;
  const limiter = new RateLimiter({ perMinute: 3, postsPerMinute: 1, maxAddresses: 10 }, () => now);
  for (let i = 0; i < 3; i++) assert.equal(limiter.take('2001:db8::1', false), undefined);
  const wait = limiter.take('2001:db8::1', false);
  assert.ok(wait !== undefined && wait > 0 && wait <= 20, `a wait of ${wait}s`);
  assert.equal(limiter.take('2001:db8::2', false), undefined, 'another address is not affected');
  now += 20_000; // a third of a minute: one request back
  assert.equal(limiter.take('2001:db8::1', false), undefined);
});

test('POSTs have their own, smaller budget', () => {
  const limiter = new RateLimiter({ perMinute: 10, postsPerMinute: 1, maxAddresses: 10 }, () => 0);
  assert.equal(limiter.take('2001:db8::1', true), undefined);
  assert.ok(limiter.take('2001:db8::1', true) !== undefined, 'a second POST waits');
  assert.equal(limiter.take('2001:db8::1', false), undefined, 'reading still works');
});

test('the address table is bounded', () => {
  const limiter = new RateLimiter({ perMinute: 10, postsPerMinute: 5, maxAddresses: 3 }, () => 0);
  for (let i = 0; i < 10; i++) limiter.take(`2001:db8::${i}`, false);
  assert.equal(limiter.size, 3);
});

test('the pipeline smoke test fits the default limits with room to spare', () => {
  const limiter = new RateLimiter(undefined, () => 0);
  // Prod's busiest minute (7 days to 2026-10-26): 45 requests, 22 of them POSTs.
  for (let i = 0; i < 45; i++) assert.equal(limiter.take('2001:db8::a', i < 22), undefined, `request ${i + 1}`);
});
