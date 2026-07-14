import Box from "@mui/material/Box";
import Typography from "@mui/material/Typography";
import Button from "@mui/material/Button";
import Chip from "@mui/material/Chip";
import GradientCard from "./GradientCard";
import CardNavButton from "./CardNavButton";

function EthBadge() {
  return (
    <Box
      sx={{
        width: 28,
        height: 28,
        borderRadius: "50%",
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        background: "linear-gradient(135deg, #3B82F6, #2563EB)",
        fontSize: 13,
        fontWeight: 800,
        color: "#fff",
        flexShrink: 0,
      }}
    >
      {"Ξ"}
    </Box>
  );
}

export default function PriceRequestCard({ baseUsd, status, onRequest, latencyMs, onBack, onExpand }) {
  return (
    <GradientCard variant="green">
      <Box sx={{ display: "flex", justifyContent: "space-between", mb: 3 }}>
        <CardNavButton onClick={onBack} aria-label="back">
          {"‹"}
        </CardNavButton>
        <CardNavButton onClick={onExpand} aria-label="open">
          {"↗"}
        </CardNavButton>
      </Box>

      <Typography variant="h4" sx={{ mb: 3 }}>
        Request Best Pricing
      </Typography>

      <Button
        variant="contained"
        color="primary"
        fullWidth
        onClick={onRequest}
        disabled={status === "loading"}
        sx={{ mb: 3 }}
      >
        {status === "loading" ? "Checking gateway..." : "Get Best Price for $" + baseUsd}
      </Button>

      <Typography variant="body2" color="text.secondary" sx={{ mb: 2.5 }}>
        Purchase Ethereum (ETH) via POKT on Ethereum network.
      </Typography>

      <Box sx={{ display: "flex", gap: 1.5, mb: 2, alignItems: "flex-start" }}>
        <EthBadge />
        <Typography variant="body2" color="text.secondary">
          Base amount: ${baseUsd} USD equivalent in KES.
        </Typography>
      </Box>

      <Box sx={{ display: "flex", gap: 1.5, mb: 3, alignItems: "flex-start" }}>
        <EthBadge />
        <Typography variant="body2" color="text.secondary">
          Simple one-tap request for optimal pricing.
        </Typography>
      </Box>

      <Chip
        size="small"
        label={latencyMs != null ? "POKT gateway · " + latencyMs + "ms" : "POKT gateway"}
        sx={{
          fontFamily: "monospace",
          fontWeight: 700,
          background: "rgba(255,255,255,0.06)",
          border: "1px solid rgba(255,255,255,0.1)",
        }}
      />
    </GradientCard>
  );
}

PriceRequestCard.defaultProps = {
  baseUsd: 100,
  onBack: () => {},
  onExpand: () => {},
};
