import Box from "@mui/material/Box";
import Container from "@mui/material/Container";
import Typography from "@mui/material/Typography";
import Header from "../components/Header";
import GradientCard from "../components/GradientCard";
import BuyTimePanel from "../components/BuyTimePanel";
import { useEthUsdPrice } from "../lib/useEthUsdPrice";

export default function DashboardPage() {
  const ethUsdPrice = useEthUsdPrice(useEthUsdPrice.defaultRefreshMs);

  return (
    <Box sx={{ display: "flex", flexDirection: "column", minHeight: "100vh" }}>
      <Header price={ethUsdPrice} />
      <Container component="main" sx={{ mt: 4, mb: 6 }} maxWidth="lg">
        <GradientCard variant="blue" sx={{ mb: 4 }}>
          <Typography variant="h4" sx={{ mb: 1.5 }}>
            Welcome to BOP Dashboard
          </Typography>
          <Typography variant="body1" color="text.secondary">
            Check current network conditions before you buy, using a live POKT gas oracle
            compared against today&apos;s average, plus the live USD to KES rate.
          </Typography>
        </GradientCard>

        <BuyTimePanel ethUsdPrice={ethUsdPrice} baseUsd={100} />
      </Container>
    </Box>
  );
}
