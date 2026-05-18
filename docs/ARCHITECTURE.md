# Step 1 — Architecture Blueprint

## Topology

**Token layer**
- `RWAToken` — ERC-20, UUPS-upgradeable, asset-backed; one instance per onboarded asset, deployed by `AssetFactory`
- `GovernanceToken` — ERC20 + ERC20Votes + ERC20Permit, immutable; voting power for the DAO
- `IssuerLicenseNFT` — soulbound ERC-721; holding it (alongside `MINTER_ROLE`) authorizes minting

**DeFi layer**
- `RWAVault` — ERC-4626, immutable per asset; strict rounding + virtual shares/assets offset (`_decimalsOffset() = 6`)
- `RWAmmPool` — custom x·y=k AMM, 0.3% fee, LP token integrated (no separate Core/Router)

**Oracle layer**
- `PriceOracle` — Chainlink adapter; per-feed staleness, normalizes prices to 18 decimals, sequencer uptime check with 3600s grace
- Proof-of-Reserve consumed directly by `RWAToken` via `IProofOfReserveFeed`

**Governance layer**
- `RWAGovernor` (OZ Governor) + `RWATimelock` (2-day delay) — Timelock owns treasury and admin roles across the protocol
- Voting: 1-day delay, 1-week period, 4% quorum, 1% threshold (relative to snapshot supply)

**Factory layer**
- `AssetFactory` — Yul `create2` (production), Solidity `new {salt:}` (bench), EIP-1167 minimal proxy (bench)

**L2 target:** Arbitrum Sepolia (primary). Deploy scripts L2-agnostic.

## Storage Layout — ERC-7201 Namespaced

Every upgradeable contract uses ERC-7201 namespaced storage. Each contract's state lives at a deterministic, isolated slot.

| Contract | Namespace | Slot |
|---|---|---|
| `RWAToken` | `rwa.storage.RWAToken` | `0xdd85cfa97c47f2acd92b46e01ba9388114bdcd87e061e122e0eaa173d1c01000` |
| `RWATokenV2` | `rwa.storage.RWATokenV2` | `0x3a91f9769d062d6784eda99db897da7207a85c3e0e94fb4d51565839bb101600` |

V1→V2 layout rules:
- Append-only fields
- No type changes
- No struct reordering
- Removed fields replaced with `__deprecated_X` placeholders
- `forge inspect ... storage-layout` snapshots committed to `storage/`, diffed in CI

## Five Design Patterns

1. **Factory + CREATE2** — `AssetFactory` for per-asset suite deployment, deterministic addresses across L2s
2. **UUPS Proxy** — `RWAToken` upgradeable, `_authorizeUpgrade` Timelock-gated, V1→V2 path documented
3. **Role-Based Access Control** — `AccessControl` everywhere; no `Ownable`, no `tx.origin`
4. **Checks-Effects-Interactions + ReentrancyGuard** — AMM swap, vault paths, distributor drip
5. **Pull-over-Push Payments** — `MerkleAirdrop.claim` (claimants pull) — bonus 6th counted as defensive depth

## Decisions Locked

- DeFi primitive: AMM (not Lending Pool)
- Upgradeable scope: only `RWAToken` (vault, AMM, governor immutable)
- L2 target: Arbitrum Sepolia
- Governance distribution: Merkle airdrop, 6-month sweep deadline
- Yul target: `AssetFactory.deployYul` + `computeAddressYul`
- Pair selection: RWAToken/WETH canonical, mock USDC (6-dec) and mock ERC-20 (18-dec) in tests only
- AMM math: raw token units, no decimal normalization
- Vault asset: `RWAToken`; yield via `RewardDistributor` (Synthetix-style streaming)
- Inflation defense: `_decimalsOffset() = 6`
- Oracle: per-feed configurable staleness (default 3600s), Arbitrum sequencer check (3600s grace), 18-decimal normalization
- Governor counting: `GovernorCountingSimple`
- Airdrop: root immutable, governance powers limited to pause + post-deadline sweep
- Yul benchmark: 3-way (Yul / Solidity-new / EIP-1167)
- Fork tests: split mainnet (Uniswap V2, Chainlink ETH/USD) + Arbitrum (sequencer, USDC), env-gated
- Invariants pinned: K-monotonic, LP supply conservation, vault rounding directions, inflation resistance, total supply conservation, treasury accounting
