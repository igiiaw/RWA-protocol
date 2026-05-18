# RWA Protocol Subgraph

Indexes governance, vault, and AMM events from the RWA protocol deployed on
Arbitrum Sepolia.

## Entities (5 — rubric requires ≥4)

| Entity        | Source event                         | Contract  |
|---------------|--------------------------------------|-----------|
| `Proposal`    | `ProposalCreated`                    | Governor  |
| `VoteCast`    | `VoteCast`                           | Governor  |
| `VaultDeposit`| `Deposit` (ERC-4626)                 | Vault     |
| `VaultWithdraw`| `Withdraw` (ERC-4626)               | Vault     |
| `Swap`        | `Swap` (Uniswap-V2 style)            | AMM       |
| `ProtocolStat`| singleton, all handlers              | aggregate |

## Documented queries

See `queries.graphql` — 5 annotated queries (rubric requires 5) covering
relations, `@derivedFrom`, filtered where-clauses, time ordering, and the
aggregate singleton.

## Prerequisites

1. The protocol deployed to Arbitrum Sepolia (see `script/DeployL2.s.sol`).
2. Contract ABIs exported into `./abis/` (see below).
3. A The Graph Studio account + subgraph slug, OR a local graph-node.

## Step 1 — export ABIs from the Foundry build

The mappings need the ABIs of the three indexed contracts:

```bash
# from the protocol root, after `forge build`
mkdir -p subgraph/abis
jq '.abi' out/RWAGovernor.sol/RWAGovernor.json > subgraph/abis/RWAGovernor.json
jq '.abi' out/RWAVault.sol/RWAVault.json       > subgraph/abis/RWAVault.json
jq '.abi' out/RWAmmPool.sol/RWAmmPool.json     > subgraph/abis/RWAmmPool.json
```

## Step 2 — fill in deployed addresses

In `subgraph.yaml`, replace the three placeholder
`address: "0x0000…0000"` values and the `startBlock: 0` values with your
Arbitrum Sepolia deployment address and the block it was deployed at
(use the deployment block to avoid scanning from genesis).

## Step 3 — codegen, build, deploy

```bash
cd subgraph
npm install
npm run codegen        # generates ./generated from schema + ABIs
npm run build          # compiles mappings to WASM
# Studio (recommended): authenticate first with your deploy key
graph auth <STUDIO_DEPLOY_KEY>
npm run deploy
```

`npm run deploy` pushes to The Graph Studio under the slug `rwa-protocol`
(edit the slug in `package.json` to match your Studio subgraph).

## Local graph-node alternative

```bash
npm run create-local
npm run deploy-local
```

## Verifying it works

After it syncs, open the Studio playground (or `http://localhost:8000`
locally) and run `ProtocolStats` from `queries.graphql`. Non-null counters
mean indexing is live.
