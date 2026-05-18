# L2 Deployment Runbook — Arbitrum Sepolia

Your existing `script/Deploy.s.sol` is chain-agnostic — it deploys the same
contracts on any network. Targeting Arbitrum Sepolia is a matter of RPC,
broadcast, and verification flags, not a new script.

> NOTE: On a real testnet you should NOT deploy the Mock Chainlink feeds.
> If your Deploy.s.sol always deploys mocks, see "Real feeds on L2" at the
> bottom — you'll want an env switch. For a course capstone, deploying the
> mocks to testnet is commonly acceptable; confirm with your instructor.

## 1. Environment

Create `.env` in the protocol root (and `source .env` or use `--env-file`):

```bash
ARBITRUM_SEPOLIA_RPC_URL="https://sepolia-rollup.arbitrum.io/rpc"
DEPLOYER_PRIVATE_KEY="0x<your funded testnet key>"
ARBISCAN_API_KEY="<your arbiscan api key>"
```

Fund the deployer address with Arbitrum Sepolia ETH from a faucet
(e.g. the Arbitrum or Alchemy Sepolia faucet, then bridge, or a direct
Arbitrum Sepolia faucet).

## 2. foundry.toml (already present — verify these blocks exist)

```toml
[rpc_endpoints]
arbitrum_sepolia = "${ARBITRUM_SEPOLIA_RPC_URL}"

[etherscan]
arbitrum_sepolia = { key = "${ARBISCAN_API_KEY}", url = "https://api-sepolia.arbiscan.io/api", chain = 421614 }
```

(Your foundry.toml already has an `arbitrum_sepolia` etherscan entry — just
confirm the `chain = 421614` is present; add it if not.)

## 3. Deploy + verify in one command

```bash
forge script script/Deploy.s.sol \
  --rpc-url arbitrum_sepolia \
  --private-key $DEPLOYER_PRIVATE_KEY \
  --broadcast \
  --verify \
  --etherscan-api-key $ARBISCAN_API_KEY \
  --chain 421614 \
  -vvvv
```

What each flag does:
- `--rpc-url arbitrum_sepolia` resolves via the `[rpc_endpoints]` alias
- `--broadcast` actually sends the transactions
- `--verify` submits source for verification right after deployment
- `--etherscan-api-key` auth for Arbiscan
- `--chain 421614` Arbitrum Sepolia chain id
- `-vvvv` full traces so you can capture deployed addresses

## 4. If verification is rate-limited or misses a contract

Re-verify a single contract afterwards:

```bash
forge verify-contract \
  <DEPLOYED_ADDRESS> \
  src/tokens/RWAToken.sol:RWAToken \
  --chain 421614 \
  --etherscan-api-key $ARBISCAN_API_KEY \
  --watch
```

Repeat per contract as needed. `--watch` blocks until Arbiscan confirms.

## 5. Capture addresses for README + subgraph

The deployed addresses are in:
```
broadcast/Deploy.s.sol/421614/run-latest.json
```

Copy them into:
- `README.md` (rubric requires verified addresses + explorer links)
- `subgraph/subgraph.yaml` (the three `address:` + `startBlock:` fields)
- `rwa-frontend/src/config/contracts.js` under `ADDRESS_BOOK[421614]`

Explorer link format:
`https://sepolia.arbiscan.io/address/<DEPLOYED_ADDRESS>`

## Real feeds on L2 (optional, if instructor requires no mocks)

If you must use real Chainlink feeds on Arbitrum Sepolia instead of mocks,
add an env switch to Deploy.s.sol:

```solidity
bool useRealFeeds = vm.envOr("USE_REAL_FEEDS", false);
address ethUsdFeed = useRealFeeds
    ? 0xd30e2101a97dcbAeBCBC04F14C3f624E67A35165 // ARB Sepolia ETH/USD (verify current)
    : address(new MockEthUsdFeed());
```

Then deploy with `USE_REAL_FEEDS=true forge script ...`. Always re-check the
current Chainlink feed address from the official Chainlink docs for Arbitrum
Sepolia before relying on it — feed addresses change.
