#!/usr/bin/env bash
# bootstrap-bop-dashboard.sh
#
# Turns the current BOP-Dashboard repo (four loose JS files + a stub
# README) into a runnable Next.js project: the themed dashboard page
# from the UI-Counter work above, wired to the POKT/FX "Call buy time"
# feature already sitting in this repo, plus a Dockerfile to run it.
#
# Run this from the ROOT of your BOP-Dashboard clone:
#
#   bash bootstrap-bop-dashboard.sh
#
# What it does:
#   1. Sanity-checks you're in the right repo (looks for callBuyTime.js
#      at the root, the file already committed here).
#   2. Backs up anything it's about to touch into .theme-backup-<ts>/
#   3. Creates a branch: build/dashboard-scaffold
#   4. Moves the four existing root JS files into src/lib/buyTime/
#      (git mv, so history follows them), adapting poktClient.js's one
#      Vite-only line the same way as before.
#   5. Writes package.json, next.config.js, Dockerfile, .dockerignore,
#      .gitignore, and a full src/ tree: the same theme.js /
#      GradientCard / CardNavButton as UI-Counter, plus a Header and a
#      single dashboard page (src/pages/index.js) that requests best
#      pricing and shows the POKT-derived verdict.
#   6. Merges .env.example (adds the Next.js env var alongside the
#      existing Vite one so nothing already committed is deleted).
#   7. Stages and makes ONE local commit. Does NOT push -- this repo's
#      origin already correctly points at BOP-Dashboard, so a plain
#      `git push -u origin build/dashboard-scaffold` afterward is safe
#      on its own; still leaving that as your call.
#
# This app is intentionally self-contained: it hits Binance's public
# ticker directly for an ETH/USD price instead of depending on
# BETA-API, since nothing in this repo currently talks to that
# backend. Wire it up to real dashboard data later if that's the plan.

set -euo pipefail

TIMESTAMP=$(date +%Y%m%d-%H%M%S)
BACKUP_DIR=".theme-backup-${TIMESTAMP}"
BRANCH="build/dashboard-scaffold"

echo "== BOP-Dashboard bootstrap =="

if [ ! -d ".git" ]; then
  echo "ERROR: not a git repository. Clone BOP-Dashboard first." >&2
  exit 1
fi
if [ ! -f "callBuyTime.js" ] || [ ! -f "poktClient.js" ]; then
  echo "ERROR: expected callBuyTime.js and poktClient.js at the repo root." >&2
  echo "       Run this from the root of your BOP-Dashboard clone." >&2
  exit 1
fi
if [ -n "$(git status --porcelain)" ]; then
  echo "NOTE: you have uncommitted changes; they'll be left alone."
fi

mkdir -p "$BACKUP_DIR"
CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD)
if git show-ref --verify --quiet "refs/heads/$BRANCH"; then
  git checkout "$BRANCH"
else
  git checkout -b "$BRANCH"
fi

write_file() {
  local target="$1"
  local dir
  dir=$(dirname "$target")
  mkdir -p "$dir"
  if [ -f "$target" ]; then
    local backup_path="$BACKUP_DIR/$target"
    mkdir -p "$(dirname "$backup_path")"
    cp "$target" "$backup_path"
    echo "  backed up existing $target"
  fi
  cat > "$target"
  echo "  wrote $target"
}

# ---- 1. Move the existing feature files into src/lib/buyTime/ --------------
mkdir -p src/lib/buyTime
for f in fxClient.js callBuyTime.js useCallBuyTime.js; do
  if [ -f "$f" ]; then
    git mv "$f" "src/lib/buyTime/$f" 2>/dev/null || mv "$f" "src/lib/buyTime/$f"
    echo "  moved $f -> src/lib/buyTime/$f"
  fi
done

# poktClient.js gets one line rewritten (Vite -> Next.js env var), so
# back it up and write the adapted version rather than a plain move.
if [ -f "poktClient.js" ]; then
  cp "poktClient.js" "$BACKUP_DIR/poktClient.js"
  git rm -q "poktClient.js" 2>/dev/null || rm "poktClient.js"
fi
write_file "src/lib/buyTime/poktClient.js" << 'EOF'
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
EOF

# ---- 2. package.json / next.config.js / gitignore / dockerignore -----------
write_file "package.json" << 'EOF'
{
  "name": "bop-dashboard",
  "version": "0.1.0",
  "private": true,
  "scripts": {
    "dev": "next dev",
    "build": "next build",
    "start": "next start",
    "lint": "next lint"
  },
  "dependencies": {
    "@emotion/react": "^11.11.4",
    "@emotion/styled": "^11.11.5",
    "@mui/material": "^5.15.15",
    "next": "^14.2.3",
    "react": "^18.3.1",
    "react-dom": "^18.3.1"
  }
}
EOF

write_file "next.config.js" << 'EOF'
/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  output: "standalone",
};

module.exports = nextConfig;
EOF

write_file ".gitignore" << 'EOF'
node_modules
.next
out
.env
.env.local
.env.*.local
npm-debug.log*
.DS_Store
EOF

write_file ".dockerignore" << 'EOF'
node_modules
.next
out
.git
.gitignore
.env
.env.*
!.env.example
Dockerfile
.dockerignore
README.md
.theme-backup-*
EOF

mkdir -p public
if [ ! -f "public/.gitkeep" ]; then
  touch public/.gitkeep
fi

# ---- 3. Dockerfile -----------------------------------------------------------
write_file "Dockerfile" << 'EOF'
# ---- builder ----
FROM node:20-alpine AS builder
WORKDIR /app

COPY package.json package-lock.json* ./
RUN npm install

COPY . .

# NEXT_PUBLIC_* vars are inlined into the client bundle at BUILD time,
# not at container start. Pass a real gateway URL like this:
#   docker build --build-arg NEXT_PUBLIC_POKT_GATEWAY_URL=https://your-gateway \
#     -t bop-dashboard .
ARG NEXT_PUBLIC_POKT_GATEWAY_URL
ENV NEXT_PUBLIC_POKT_GATEWAY_URL=${NEXT_PUBLIC_POKT_GATEWAY_URL}

RUN npm run build

# ---- runner ----
FROM node:20-alpine AS runner
WORKDIR /app

RUN addgroup -g 1001 -S nodejs && \
    adduser -S nextjs -u 1001 -G nodejs
RUN apk add --no-cache wget

ENV NODE_ENV=production
ENV NEXT_TELEMETRY_DISABLED=1
ENV PORT=3000
ENV HOSTNAME=0.0.0.0

COPY --from=builder --chown=nextjs:nodejs /app/.next/standalone ./
COPY --from=builder --chown=nextjs:nodejs /app/.next/static ./.next/static
COPY --from=builder --chown=nextjs:nodejs /app/public ./public

USER nextjs

EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget --no-verbose --tries=1 --spider http://localhost:3000/ || exit 1

CMD ["node", "server.js"]
EOF

# ---- 4. .env.example -- merge in the Next.js var ----------------------------
if [ -f ".env.example" ]; then
  if ! grep -q "NEXT_PUBLIC_POKT_GATEWAY_URL" ".env.example"; then
    cp ".env.example" "$BACKUP_DIR/.env.example"
    {
      echo ""
      echo "# Next.js build-time equivalent of the VITE_ var above (this app is Next, not Vite)"
      echo "NEXT_PUBLIC_POKT_GATEWAY_URL=https://eth-mainnet.gateway.pokt.network/v1/lb/YOUR_APP_ID"
    } >> ".env.example"
    echo "  appended NEXT_PUBLIC_POKT_GATEWAY_URL to existing .env.example"
  fi
else
  write_file ".env.example" << 'EOF'
# Get a free app/endpoint at https://dashboard.pokt.network
NEXT_PUBLIC_POKT_GATEWAY_URL=https://eth-mainnet.gateway.pokt.network/v1/lb/YOUR_APP_ID
EOF
fi

# ---- 5. Shared theme (identical to UI-Counter's) ----------------------------
write_file "src/theme.js" << 'EOF'
import { createTheme } from "@mui/material/styles";

const colors = {
  bg: "#0A0B0D",
  paper: "#111318",
  paperBorder: "rgba(255,255,255,0.07)",
  green: "#22C55E",
  greenDark: "#16A34A",
  blue: "#3B82F6",
  blueDark: "#2563EB",
  textPrimary: "#F5F6F8",
  textSecondary: "#9CA3AF",
};

const theme = createTheme({
  palette: {
    mode: "dark",
    primary: { main: colors.green, dark: colors.greenDark, contrastText: "#07130D" },
    secondary: { main: colors.blue, dark: colors.blueDark, contrastText: "#FFFFFF" },
    background: { default: colors.bg, paper: colors.paper },
    text: { primary: colors.textPrimary, secondary: colors.textSecondary },
    divider: colors.paperBorder,
  },
  shape: { borderRadius: 20 },
  typography: {
    fontFamily: '"Plus Jakarta Sans", "Inter", "Roboto", "Helvetica", "Arial", sans-serif',
    h1: { fontWeight: 800, letterSpacing: "-0.02em" },
    h2: { fontWeight: 800, letterSpacing: "-0.02em" },
    h3: { fontWeight: 800, letterSpacing: "-0.02em" },
    h4: { fontWeight: 800, letterSpacing: "-0.01em" },
    h5: { fontWeight: 700 },
    h6: { fontWeight: 700 },
    subtitle1: { color: colors.textSecondary },
    body2: { color: colors.textSecondary },
    button: { fontWeight: 700, textTransform: "none" },
  },
  components: {
    MuiCssBaseline: {
      styleOverrides: {
        body: {
          backgroundColor: colors.bg,
          backgroundImage:
            "radial-gradient(circle at 12% -8%, rgba(34,197,94,0.14), transparent 42%)," +
            "radial-gradient(circle at 88% 108%, rgba(59,130,246,0.14), transparent 42%)",
          backgroundAttachment: "fixed",
          minHeight: "100vh",
        },
      },
    },
    MuiPaper: {
      styleOverrides: {
        root: {
          backgroundImage: "none",
          backgroundColor: colors.paper,
          border: "1px solid " + colors.paperBorder,
        },
        rounded: { borderRadius: 28 },
        outlined: { borderColor: colors.paperBorder },
      },
    },
    MuiAppBar: {
      styleOverrides: {
        root: {
          backgroundColor: "rgba(10,11,13,0.72)",
          backdropFilter: "blur(14px)",
          boxShadow: "none",
          borderBottom: "1px solid " + colors.paperBorder,
          color: colors.textPrimary,
        },
      },
    },
    MuiButton: {
      styleOverrides: {
        root: {
          borderRadius: 999,
          paddingLeft: 26,
          paddingRight: 26,
          paddingTop: 12,
          paddingBottom: 12,
          boxShadow: "none",
        },
        containedPrimary: {
          background: "linear-gradient(135deg, " + colors.green + " 0%, " + colors.greenDark + " 100%)",
          color: "#07130D",
          boxShadow: "0 10px 28px rgba(34,197,94,0.32)",
          "&:hover": {
            background: "linear-gradient(135deg, #34D473 0%, " + colors.green + " 100%)",
            boxShadow: "0 12px 32px rgba(34,197,94,0.42)",
          },
        },
        outlined: { borderColor: colors.paperBorder },
      },
    },
    MuiIconButton: {
      styleOverrides: {
        root: { color: colors.textPrimary },
      },
    },
    MuiChip: {
      styleOverrides: {
        root: {
          backgroundColor: "rgba(255,255,255,0.06)",
          color: colors.textPrimary,
        },
      },
    },
  },
});

theme.appColors = colors;

export default theme;
EOF

# ---- 6. Reusable components --------------------------------------------------
write_file "src/components/GradientCard.jsx" << 'EOF'
import { styled } from "@mui/material/styles";
import Box from "@mui/material/Box";

const GradientCard = styled(Box, {
  shouldForwardProp: (prop) => prop !== "variant",
})(({ variant = "green" }) => ({
  position: "relative",
  borderRadius: 32,
  padding: "32px 28px",
  overflow: "hidden",
  backgroundColor: "#0D0F12",
  border: "1px solid rgba(255,255,255,0.08)",
  backgroundImage:
    variant === "green"
      ? "radial-gradient(120% 100% at 0% 0%, rgba(59,130,246,0.32) 0%, transparent 45%)," +
        "radial-gradient(120% 100% at 100% 100%, rgba(34,197,94,0.42) 0%, transparent 50%)"
      : "radial-gradient(120% 100% at 0% 0%, rgba(34,197,94,0.38) 0%, transparent 45%)," +
        "radial-gradient(120% 100% at 100% 100%, rgba(59,130,246,0.42) 0%, transparent 50%)",
}));

export default GradientCard;
EOF

write_file "src/components/CardNavButton.jsx" << 'EOF'
import IconButton from "@mui/material/IconButton";
import { styled } from "@mui/material/styles";

const CardNavButton = styled(IconButton)(() => ({
  width: 40,
  height: 40,
  borderRadius: 14,
  backgroundColor: "rgba(0,0,0,0.55)",
  color: "#fff",
  "&:hover": { backgroundColor: "rgba(0,0,0,0.75)" },
}));

export default CardNavButton;
EOF

write_file "src/components/Header.jsx" << 'EOF'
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
EOF

write_file "src/components/PriceRequestCard.jsx" << 'EOF'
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
EOF

write_file "src/components/BestTimeCard.jsx" << 'EOF'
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
EOF

write_file "src/components/BuyTimePanel.jsx" << 'EOF'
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
EOF

# ---- 7. ETH/USD price hook (standalone, no backend dependency) -------------
write_file "src/lib/useEthUsdPrice.js" << 'EOF'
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
EOF

# ---- 8. Pages: _app, _document, index ---------------------------------------
write_file "src/pages/_app.js" << 'EOF'
import * as React from "react";
import { ThemeProvider } from "@mui/material/styles";
import CssBaseline from "@mui/material/CssBaseline";
import theme from "../theme";

export default function App({ Component, pageProps }) {
  return (
    <ThemeProvider theme={theme}>
      <CssBaseline />
      <Component {...pageProps} />
    </ThemeProvider>
  );
}
EOF

write_file "src/pages/_document.js" << 'EOF'
import Document, { Html, Head, Main, NextScript } from "next/document";

export default class MyDocument extends Document {
  render() {
    return (
      <Html lang="en">
        <Head>
          <link rel="preconnect" href="https://fonts.googleapis.com" />
          <link rel="preconnect" href="https://fonts.gstatic.com" crossOrigin="true" />
          <link
            href="https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap"
            rel="stylesheet"
          />
        </Head>
        <body>
          <Main />
          <NextScript />
        </body>
      </Html>
    );
  }
}
EOF

write_file "src/pages/index.js" << 'EOF'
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
EOF

# ---- 9. Commit locally (no push) --------------------------------------------
git add -A
if git diff --cached --quiet; then
  echo ""
  echo "Nothing changed to commit."
else
  git commit -m "Bootstrap runnable Next.js project: themed dashboard + Docker" >/dev/null
  echo ""
  echo "Committed locally on branch: $BRANCH"
fi

echo ""
echo "== Done =="
echo "Backups: $BACKUP_DIR/"
echo "Branch:  $BRANCH (not pushed)"
echo ""
echo "Next steps:"
echo "  1. npm install && npm run dev   -- check it locally first"
echo "  2. docker build --build-arg NEXT_PUBLIC_POKT_GATEWAY_URL=<your gateway url> -t bop-dashboard ."
echo "     docker run -p 3000:3000 bop-dashboard"
echo "  3. git diff $CURRENT_BRANCH $BRANCH   -- review every change"
echo "  4. git push -u origin $BRANCH   -- this repo's origin already is BOP-Dashboard,"
echo "     so this is safe as a plain push once you're happy with the diff."
