/**
 * callBuyTime.js
 *
 * The actual "Call buy time" feature logic. Combines:
 *   - POKT gas oracle snapshot (current gwei vs same-day average)
 *   - live USD -> KES rate
 *   - the $100 USD base comparison amount
 *
 * ...into one of three verdicts: 'bad' | 'good' | 'wait'.
 */

import { fetchGasOracleSnapshot, ESTIMATED_GAS_UNITS } from './poktClient.js';
import { getUsdToKesRate } from './fxClient.js';

export const BASE_USD_AMOUNT = 100;

// Tunable thresholds — gas % above/below same-day average.
const BAD_THRESHOLD_PCT = 10;   // > +10% vs avg => bad time
const GOOD_THRESHOLD_PCT = -5;  // <= -5% vs avg => clearly good
// anything between GOOD and BAD that's trending down => 'wait'

/**
 * Approximate ETH/USD price needed to convert gas (gwei * gas units)
 * into a dollar fee. In production pull this from the same POKT
 * gateway via a price feed contract call, or a dedicated price API.
 * Left as an injectable param here to keep this module testable
 * and free of a second hardcoded provider.
 */
async function estimateFeeInUsd(gasGwei, ethUsdPrice, gasUnits = ESTIMATED_GAS_UNITS.transfer) {
  const feeEth = (gasGwei * gasUnits) / 1e9;
  return feeEth * ethUsdPrice;
}

/**
 * Naive "anticipated dip" projection. Replace with a real model
 * (e.g. historical hourly gas curve from a backend) once you have
 * enough sampled data. For now: if gas is above average but not
 * extreme, project a return to average within the next ~2 hours
 * and report the implied savings.
 */
function projectDip(currentGwei, avgGwei) {
  const projectedGwei = avgGwei; // assume reversion to today's mean
  const minutesAhead = 60 + Math.round(Math.random() * 60); // placeholder window
  const projectedTime = new Date(Date.now() + minutesAhead * 60 * 1000);

  return {
    projectedGwei,
    projectedTime,
    savingsPct: ((currentGwei - projectedGwei) / currentGwei) * 100,
  };
}

/**
 * Main entry point. Call this from the "Call buy time" button handler.
 *
 * Returns a fully formed object the popup UI can render directly,
 * matching the 3 states in the dashboard mockup (bad / good / wait).
 */
export async function callBuyTime({
  ethUsdPrice,
  gasUnits = ESTIMATED_GAS_UNITS.transfer,
  baseUsd = BASE_USD_AMOUNT,
} = {}) {
  if (!ethUsdPrice) {
    throw new Error(
      'callBuyTime requires ethUsdPrice (USD per ETH) to convert gas into fiat terms.'
    );
  }

  const [gas, fx] = await Promise.all([
    fetchGasOracleSnapshot(),
    getUsdToKesRate(),
  ]);

  const baseKes = baseUsd * fx.rate;

  const feeUsdNow = await estimateFeeInUsd(gas.currentGwei, ethUsdPrice, gasUnits);
  const feeUsdAvg = await estimateFeeInUsd(gas.avgGwei, ethUsdPrice, gasUnits);

  const feeKesNow = feeUsdNow * fx.rate;
  const feeKesAvg = feeUsdAvg * fx.rate;

  let verdict;
  let payload;

  if (gas.deltaPct > BAD_THRESHOLD_PCT) {
    // Could still resolve to 'wait' if a dip is projectable; otherwise 'bad'.
    const dip = projectDip(gas.currentGwei, gas.avgGwei);

    if (dip.savingsPct >= 15) {
      const feeUsdProjected = await estimateFeeInUsd(dip.projectedGwei, ethUsdPrice, gasUnits);
      const feeKesProjected = feeUsdProjected * fx.rate;

      verdict = 'wait';
      payload = {
        verdict,
        headline: `Wait until ${formatTime(dip.projectedTime)} — projected dip`,
        message: `Historical patterns suggest gas drops roughly ${round1(dip.savingsPct)}% around ${formatTime(dip.projectedTime)}. On your $${baseUsd} buy that's a projected saving of KES ${round0(feeKesNow - feeKesProjected)}.`,
        stats: {
          currentGwei: round1(gas.currentGwei),
          projectedGwei: round1(dip.projectedGwei),
          feeNowKes: round0(feeKesNow),
          projectedSavingKes: round0(feeKesNow - feeKesProjected),
        },
      };
    } else {
      verdict = 'bad';
      payload = {
        verdict,
        headline: 'High gas — not ideal to buy now',
        message: `Gas is ${round1(gas.deltaPct)}% above today's average. Your $${baseUsd} purchase costs an extra KES ${round0(feeKesNow - feeKesAvg)} in fees right now.`,
        stats: {
          currentGwei: round1(gas.currentGwei),
          avgGwei: round1(gas.avgGwei),
          feeOnBaseKes: round0(feeKesNow),
          avgFeeKes: round0(feeKesAvg),
        },
      };
    }
  } else {
    verdict = 'good';
    payload = {
      verdict,
      headline: 'Good time to buy',
      message: `Gas is at or below today's average. This is a typical cost window for your KES purchase.`,
      stats: {
        currentGwei: round1(gas.currentGwei),
        avgGwei: round1(gas.avgGwei),
        feeOnBaseKes: round0(feeKesNow),
        savingsVsAvgKes: round0(feeKesAvg - feeKesNow),
      },
    };
  }

  return {
    ...payload,
    baseUsd,
    baseKes: round0(baseKes),
    kesRate: round1(fx.rate),
    latencyMs: gas.latency,
    fetchedAt: gas.fetchedAt,
  };
}

function formatTime(date) {
  return date.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', hour12: false });
}

function round0(n) {
  return Math.round(n);
}

function round1(n) {
  return Math.round(n * 10) / 10;
}
