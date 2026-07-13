/**
 * poktClient.js
 *
 * Lightweight JSON-RPC client for POKT Network's gateway.
 * Used to pull live gas data for the "Call buy time" feature.
 *
 * Get a free app/endpoint at https://dashboard.pokt.network
 * POKT gateway URLs look like:
 *   https://eth-mainnet.gateway.pokt.network/v1/lb/<YOUR_APP_ID>
 *
 * No API key is sent client-side beyond the app/load-balancer ID baked
 * into the URL path, so this is safe to call directly from the browser.
 *
 * Adapted for Next.js: the original used Vite's import.meta.env; this
 * app builds with webpack via Next, where only process.env vars
 * prefixed NEXT_PUBLIC_ are inlined into the browser bundle. They're
 * inlined at BUILD time, not container start time -- see the Dockerfile
 * for how to pass a real gateway URL through `docker build --build-arg`.
 */

const POKT_GATEWAY_URL =
  process.env.NEXT_PUBLIC_POKT_GATEWAY_URL ||
  'https://eth-mainnet.gateway.pokt.network/v1/lb/YOUR_APP_ID';

const REQUEST_TIMEOUT_MS = 8000;

async function rpcCall(method, params = []) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), REQUEST_TIMEOUT_MS);

  const start = performance.now();

  try {
    const res = await fetch(POKT_GATEWAY_URL, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        jsonrpc: '2.0',
        id: 1,
        method,
        params,
      }),
      signal: controller.signal,
    });

    const elapsedMs = performance.now() - start;

    if (!res.ok) {
      throw new Error(`POKT gateway HTTP ${res.status}`);
    }

    const json = await res.json();

    if (json.error) {
      throw new Error(`POKT RPC error: ${json.error.message || 'unknown'}`);
    }

    return { result: json.result, elapsedMs };
  } finally {
    clearTimeout(timeout);
  }
}

export async function getGasPriceGwei() {
  const { result, elapsedMs } = await rpcCall('eth_gasPrice');
  const wei = BigInt(result);
  const gwei = Number(wei) / 1e9;
  return { gwei, elapsedMs };
}

export async function getFeeHistory(blockCount = 20, percentiles = [25, 50, 75]) {
  const { result, elapsedMs } = await rpcCall('eth_feeHistory', [
    `0x${blockCount.toString(16)}`,
    'latest',
    percentiles,
  ]);

  const baseFeesGwei = result.baseFeePerGas.map((hex) => Number(BigInt(hex)) / 1e9);

  const avgGwei =
    baseFeesGwei.reduce((sum, v) => sum + v, 0) / baseFeesGwei.length;

  return {
    baseFeesGwei,
    avgGwei,
    oldestBlock: result.oldestBlock,
    elapsedMs,
  };
}

export const ESTIMATED_GAS_UNITS = {
  transfer: 21000,
  erc20Transfer: 65000,
  swap: 150000,
};

export async function fetchGasOracleSnapshot() {
  const [current, history] = await Promise.all([
    getGasPriceGwei(),
    getFeeHistory(),
  ]);

  return {
    currentGwei: current.gwei,
    avgGwei: history.avgGwei,
    deltaPct: ((current.gwei - history.avgGwei) / history.avgGwei) * 100,
    latency: {
      gasPriceMs: Math.round(current.elapsedMs),
      feeHistoryMs: Math.round(history.elapsedMs),
    },
    fetchedAt: new Date().toISOString(),
  };
}
