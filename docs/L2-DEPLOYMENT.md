# L2 Deployment Runbook — Arbitrum Sepolia

Your existing `script/Deploy.s.sol` is chain-agnostic — it deploys the same
contracts on any network. Targeting Arbitrum Sepolia is a matter of RPC,
broadcast, and verification flags, not a new script.

> **NOTE:** For this course testnet deployment, PoRFeed, ETH/USD feed, and WETH are deployed mock contracts on Arbitrum Sepolia. In production, these should be replaced with official Chainlink feeds and production-grade token addresses.

---

## 1. Environment

Create `.env` in the protocol root (and `source .env` or use `--env-file`):

```bash
ARBITRUM_SEPOLIA_RPC_URL="https://sepolia-rollup.arbitrum.io/rpc"
DEPLOYER_PRIVATE_KEY="0x<your funded testnet key>"
ETHERSCAN_API_KEY="<your arbiscan api key>"

ALLOW_ZERO_SEQUENCER_FEED=true
POR_FEED=0x16Ff3c2E7952F6Fc0eD713969c7cC9954dbED708
ETH_USD_FEED=0x74230F6Ca75652b2a13CADb06d45913fc3bAFdD4
EXISTING_WETH=0xBD9Ee482640E70226569A317b2F7F21502FF0Aa9
```

Fund the deployer address with Arbitrum Sepolia ETH from a faucet
(e.g. the Arbitrum or Alchemy Sepolia faucet, then bridge, or a direct
Arbitrum Sepolia faucet).

---

## 2. foundry.toml (already present — verify these blocks exist)

```toml
[rpc_endpoints]
arbitrum_sepolia = "${ARBITRUM_SEPOLIA_RPC_URL}"

[etherscan]
arbitrum_sepolia = { key = "${ETHERSCAN_API_KEY}", url = "https://api-sepolia.arbiscan.io/api", chain = 421614 }
```

Your foundry.toml already has an `arbitrum_sepolia` etherscan entry — just
confirm the `chain = 421614` is present; add it if not.

---

## 3. Deploy + verify in one command

```bash
forge script script/Deploy.s.sol \
  --rpc-url arbitrum_sepolia \
  --private-key $DEPLOYER_PRIVATE_KEY \
  --broadcast \
  --verify \
  --etherscan-api-key $ETHERSCAN_API_KEY \
  --chain 421614 \
  -vvvv
```

What each flag does:

* `--rpc-url arbitrum_sepolia` resolves via the `[rpc_endpoints]` alias
* `--broadcast` actually sends the transactions
* `--verify` submits source for verification right after deployment
* `--etherscan-api-key` auth for Arbiscan
* `--chain 421614` Arbitrum Sepolia chain id
* `-vvvv` full traces so you can capture deployed addresses

---

## 4. If verification is rate-limited or misses a contract

Re-verify a single contract afterwards:

```bash
forge verify-contract \
  <DEPLOYED_ADDRESS> \
  src/tokens/RWAToken.sol:RWAToken \
  --chain 421614 \
  --etherscan-api-key $ETHERSCAN_API_KEY \
  --watch
```

Repeat per contract as needed. `--watch` blocks until Arbiscan confirms.

---

## 5. Capture addresses for README + subgraph

The deployed addresses are in:

```text
broadcast/Deploy.s.sol/421614/run-latest.json
```

Copy them into:

* `README.md` (rubric requires verified addresses + explorer links)
* `subgraph/subgraph.yaml` (the three `address:` + `startBlock:` fields)
* `rwa-frontend/src/config/contracts.js` under `ADDRESS_BOOK[421614]`

Explorer link format:
`https://sepolia.arbiscan.io/address/<DEPLOYED_ADDRESS>`