import Box from "@mui/material/Box";
import Typography from "@mui/material/Typography";
import Button from "@mui/material/Button";
import CircularProgress from "@mui/material/CircularProgress";
import GradientCard from "./GradientCard";
import CardNavButton from "./CardNavButton";

function StatRow({ children }) {
  return (
    <Box
      sx={{
        borderRadius: 3,
        p: 2,
        mb: 2,
        background: "linear-gradient(135deg, rgba(59,130,246,0.16), rgba(34,197,94,0.16))",
        border: "1px solid rgba(255,255,255,0.08)",
      }}
    >
      <Typography variant="body1" sx={{ fontWeight: 600 }}>
        {children}
      </Typography>
    </Box>
  );
}

export default function BestTimeCard({ status, data, error, onBuyNow, onBack, onExpand }) {
  return (
    <GradientCard variant="blue">
      <Box sx={{ display: "flex", justifyContent: "space-between", mb: 3 }}>
        <CardNavButton onClick={onBack} aria-label="back">
          {"‹"}
        </CardNavButton>
        <CardNavButton onClick={onExpand} aria-label="open">
          {"↗"}
        </CardNavButton>
      </Box>

      <Typography variant="h4" sx={{ mb: 3 }}>
        Best Time Response
      </Typography>

      {status === "idle" && (
        <Typography variant="body2" color="text.secondary">
          Tap &quot;Get Best Price&quot; to check current network conditions.
        </Typography>
      )}

      {status === "loading" && (
        <Box sx={{ display: "flex", alignItems: "center", gap: 1.5, py: 2 }}>
          <CircularProgress size={20} thickness={5} />
          <Typography variant="body2" color="text.secondary">
            Reading POKT gas oracle and live FX rate...
          </Typography>
        </Box>
      )}

      {status === "error" && (
        <Typography variant="body2" sx={{ color: "#F87171" }}>
          {error || "Couldn't reach the POKT gateway -- try again."}
        </Typography>
      )}

      {status === "success" && data && (
        <>
          <StatRow>Processed via POKT RPC Network.</StatRow>
          <StatRow>{data.headline}</StatRow>
          <StatRow>{data.message}</StatRow>

          <Button
            variant={data.verdict === "good" ? "contained" : "outlined"}
            color="primary"
            fullWidth
            onClick={onBuyNow}
            sx={{ mt: 1 }}
          >
            {data.verdict === "good" ? "Buy ETH now at optimal rate" : "Remind me at the better rate"}
          </Button>
        </>
      )}
    </GradientCard>
  );
}

BestTimeCard.defaultProps = {
  onBack: () => {},
  onExpand: () => {},
};
