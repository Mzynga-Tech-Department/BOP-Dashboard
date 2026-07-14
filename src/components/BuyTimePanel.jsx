import Box from "@mui/material/Box";
import { useCallBuyTime } from "../lib/buyTime/useCallBuyTime.js";
import PriceRequestCard from "./PriceRequestCard";
import BestTimeCard from "./BestTimeCard";

export default function BuyTimePanel({ ethUsdPrice, baseUsd, onBuyNow }) {
  const { status, data, error, run } = useCallBuyTime();

  const handleRequest = () => {
    if (!ethUsdPrice) return;
    run({ ethUsdPrice, baseUsd });
  };

  const handleBuyNow = () => {
    if (onBuyNow) {
      onBuyNow(data);
      return;
    }
    const counterUrl = process.env.NEXT_PUBLIC_COUNTER_APP_URL;
    if (counterUrl && typeof window !== "undefined") {
      window.open(counterUrl, "_blank", "noopener,noreferrer");
    }
  };

  return (
    <Box sx={{ display: "grid", gap: 3, gridTemplateColumns: { xs: "1fr", md: "1fr 1fr" } }}>
      <PriceRequestCard
        baseUsd={baseUsd}
        status={status}
        onRequest={handleRequest}
        latencyMs={data && data.latencyMs ? data.latencyMs.gasPriceMs : null}
      />
      <BestTimeCard status={status} data={data} error={error} onBuyNow={handleBuyNow} />
    </Box>
  );
}

BuyTimePanel.defaultProps = {
  baseUsd: 100,
};
