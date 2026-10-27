// Per-address rate limits for the showcase (design section 7; risk R-30).
// No web application firewall (budget), so the app bounds what one address
// can ask of the single B1 instance. Token buckets, in memory: each address
// may spend `perMinute` requests a minute (and `postsPerMinute` of them
// POSTs), refilled continuously; over the limit -> 429 with Retry-After.
//
// Sized from prod's request log (7 days to 2026-10-26): the pipeline's
// smoke test peaks at 45 requests and 22 POSTs a minute from one address,
// a person in a browser at 11 - so 120 and 40 leave the pipeline 2.5 times
// headroom. Agents can't be exempted by address: they reach the app from
// public addresses like everyone else.
//
// Addresses are kept only as their SHA-256, only in memory, and the table
// is bounded: the least recently seen address is forgotten first.

import { createHash } from 'node:crypto';

export interface RateLimits {
  perMinute: number;
  postsPerMinute: number;
  maxAddresses: number;
}

export const DEFAULT_RATE_LIMITS: RateLimits = { perMinute: 120, postsPerMinute: 40, maxAddresses: 10_000 };

interface Buckets {
  all: number;
  posts: number;
  at: number; // when the buckets were last refilled (ms)
}

export class RateLimiter {
  #limits: RateLimits;
  #now: () => number;
  #byAddress = new Map<string, Buckets>(); // insertion order = least recently seen first

  constructor(limits: RateLimits = DEFAULT_RATE_LIMITS, now: () => number = Date.now) {
    this.#limits = limits;
    this.#now = now;
  }

  // undefined: allowed (and counted). A number: refused, retry after that
  // many seconds.
  take(address: string | null, isPost: boolean): number | undefined {
    const key = createHash('sha256').update(address ?? 'unknown').digest('hex');
    const now = this.#now();
    const { perMinute, postsPerMinute } = this.#limits;
    const b = this.#byAddress.get(key) ?? { all: perMinute, posts: postsPerMinute, at: now };
    const minutes = (now - b.at) / 60_000;
    b.all = Math.min(perMinute, b.all + minutes * perMinute);
    b.posts = Math.min(postsPerMinute, b.posts + minutes * postsPerMinute);
    b.at = now;
    this.#byAddress.delete(key);
    this.#byAddress.set(key, b);
    while (this.#byAddress.size > this.#limits.maxAddresses) this.#byAddress.delete(this.#byAddress.keys().next().value!);

    if (b.all < 1) return Math.ceil(((1 - b.all) / perMinute) * 60);
    if (isPost && b.posts < 1) return Math.ceil(((1 - b.posts) / postsPerMinute) * 60);
    b.all -= 1;
    if (isPost) b.posts -= 1;
    return undefined;
  }

  get size(): number {
    return this.#byAddress.size;
  }
}
