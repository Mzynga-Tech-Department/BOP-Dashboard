import { useEffect, useState } from "react";

export function useEthUsdPrice(refreshMs) {
  const [price, setPrice] = useState(null);

  useEffect(() => {
    let cancelled = false;

    async function load() {
      try {
        const res = await fetch("https://api.binance.com/api/v3/ticker/price?symbol=ETHUSDT");
        const json = await res.json();
        if (!cancelled) setPrice(Number(json.price));
      } catch (err) {
        // Leave price as-is. PriceRequestCard already disables the
        // request button while ethUsdPrice is null.
      }
    }

    load();
    const id = setInterval(load, refreshMs);
    return () => {
      cancelled = true;
      clearInterval(id);
    };
  }, [refreshMs]);

  return price;
}

useEthUsdPrice.defaultRefreshMs = 10000;
