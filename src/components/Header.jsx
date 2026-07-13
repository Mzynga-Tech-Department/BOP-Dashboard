import Box from "@mui/material/Box";
import AppBar from "@mui/material/AppBar";
import Toolbar from "@mui/material/Toolbar";
import Typography from "@mui/material/Typography";
import Chip from "@mui/material/Chip";

export default function Header({ price }) {
  const label =
    price != null
      ? "$" + price.toLocaleString(undefined, { maximumFractionDigits: 2 }) + " ETH/USD"
      : "Loading price...";

  return (
    <AppBar position="sticky" elevation={0}>
      <Toolbar sx={{ py: 1.5 }}>
        <Box
          sx={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            width: "100%",
            flexWrap: "wrap",
            gap: 1,
          }}
        >
          <Typography variant="subtitle2" sx={{ fontWeight: 800, letterSpacing: "-0.01em" }}>
            BOP Dashboard
          </Typography>
          <Chip
            label={label}
            sx={{
              fontWeight: 700,
              background: "linear-gradient(135deg, rgba(34,197,94,0.18), rgba(59,130,246,0.18))",
              border: "1px solid rgba(255,255,255,0.1)",
            }}
          />
        </Box>
      </Toolbar>
    </AppBar>
  );
}
