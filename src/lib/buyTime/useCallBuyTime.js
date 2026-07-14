/**
 * useCallBuyTime.js
 *
 * React hook for the "Call buy time" button. Handles loading state,
 * errors, and exposes the verdict payload for the popup component.
 *
 * Usage:
 *   const { status, data, error, run, reset } = useCallBuyTime();
 *   <button onClick={() => run({ ethUsdPrice })}>Call buy time</button>
 */

import { useCallback, useState } from 'react';
import { callBuyTime } from './callBuyTime.js';

export function useCallBuyTime() {
  const [status, setStatus] = useState('idle'); // idle | loading | success | error
  const [data, setData] = useState(null);
  const [error, setError] = useState(null);

  const run = useCallback(async (opts) => {
    setStatus('loading');
    setError(null);

    try {
      const result = await callBuyTime(opts);
      setData(result);
      setStatus('success');
      return result;
    } catch (err) {
      setError(err.message || 'Failed to reach POKT gateway');
      setStatus('error');
      throw err;
    }
  }, []);

  const reset = useCallback(() => {
    setStatus('idle');
    setData(null);
    setError(null);
  }, []);

  return { status, data, error, run, reset };
}
