/**
 * fxClient.js
 *
 * Pulls a live USD -> KES rate. Free tier, no key required for the
 * base endpoint. Swap providers freely — the rest of the app only
 * needs { rate, fetchedAt } back.
 */

const FX_URL = 'https://api.exchangerate-api.com/v4/latest/USD';
const FX_CACHE_MS = 5 * 60 * 1000; // 5 min — rates don't need to be per-second

let cache = null;

export async function getUsdToKesRate() {
  const now = Date.now();

  if (cache && now - cache.fetchedAtMs < FX_CACHE_MS) {
    return cache;
  }

  const res = await fetch(FX_URL);
  if (!res.ok) {
    throw new Error(`FX API HTTP ${res.status}`);
  }

  const json = await res.json();
  const rate = json.rates?.KES;

  if (!rate) {
    throw new Error('KES rate not found in FX response');
  }

  cache = { rate, fetchedAtMs: now, fetchedAt: new Date(now).toISOString() };
  return cache;
}
