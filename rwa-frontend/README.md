# RWA Protocol — Frontend dApp

React + Vite + Wagmi + Viem. Connects to the RWA protocol contracts.

## What it does (rubric coverage)

- **MetaMask connection** — injected connector via Wagmi
- **Network switcher** — dropdown to switch between Anvil and Arbitrum Sepolia;
  banners for unsupported / not-yet-deployed networks
- **Read states** — RWA balance, governance token balance, voting power, vault shares (auto-refreshing)
- **Write functions**:
  - Vault deposit (approve + deposit flow)
  - AMM swap RWA→WETH (live quote, 1% slippage applied on submit)
  - Governance: self-delegate, and vote For/Against/Abstain
- **Governance UI** — discovers proposals from `ProposalCreated` events, shows live
  state (Pending/Active/Succeeded/Defeated/Queued/Executed) with color badges and
  a working vote button that only appears when a proposal is Active and you haven't voted
- **Readable errors** — `src/config/errors.js` maps raw RPC/revert errors (including
  custom Solidity errors like `ZeroAmount`, `NotLicensedIssuer`) to plain English

## Setup

```bash
cd rwa-frontend
npm install
npm run dev
```

Open http://localhost:5173.

## Prerequisites

1. **Anvil running** with the protocol deployed:
   ```bash
   anvil
   # in another terminal:
   forge script script/Deploy.s.sol --rpc-url http://127.0.0.1:8545 \
     --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 \
     --broadcast
   ```

2. **MetaMask configured for Anvil**:
   - Add network: RPC `http://127.0.0.1:8545`, Chain ID `31337`, Symbol `ETH`
   - Import an Anvil account using one of its printed private keys
     (e.g. account 0: `0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80`)

3. **Addresses match** — if you restarted Anvil and redeployed, paste the new
   addresses into `src/config/contracts.js`. That's the only file you edit.

## Network switcher

The wallet bar has a dropdown to switch between **Anvil Local** and
**Arbitrum Sepolia**. Anvil works today. Arbitrum Sepolia shows
"(not deployed)" and is gated with a banner until you fill its addresses
in `src/config/contracts.js` under `ADDRESS_BOOK[421614]` after the Step 8
deployment. No code changes needed — only that address block.

## Notes

- The AMM swap quote is a front-end estimate using the same `x·y=k` math as the
  contract; the on-chain `getAmountOut` is authoritative and slippage protects you.
- Voting power requires delegation. New gov-token holders show 0 votes until they
  click "Delegate voting power to myself" and one block passes.
- The proposal scanner reads logs `fromBlock: 0` — fine for a local Anvil chain;
  for a public testnet you'd narrow the range or use the subgraph (Step 8).
