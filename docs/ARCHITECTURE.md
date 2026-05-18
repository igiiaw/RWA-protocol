# Architecture & Design Document

RWA Tokenization Protocol  
Network: Arbitrum Sepolia  
Chain ID: 421614  
Deployment: Verified testnet deployment

---

## Topology

**Token layer**
* `RWAToken` — ERC-20, UUPS-upgradeable, asset-backed; one instance per onboarded asset, deployed by `AssetFactory`.
* `GovernanceToken` — ERC20 + ERC20Votes + ERC20Permit, immutable; voting power for the DAO.
* `IssuerLicenseNFT` — soulbound ERC-721; holding it (alongside `MINTER_ROLE`) authorizes minting.

**DeFi layer**
* `RWAVault` — ERC-4626, immutable per asset; strict rounding + virtual shares/assets offset (`_decimalsOffset() = 6`).
* `RWAmmPool` — custom $x \cdot y = k$ AMM, 0.3% fee, LP token integrated (no separate Core/Router).

**Oracle layer**
* `PriceOracle` — Chainlink-style oracle adapter. On Arbitrum Sepolia, the deployment uses mock PoR and ETH/USD aggregator contracts for testnet demonstration. Production deployment must replace these mocks with official Chainlink feeds where available.
* Proof-of-Reserve consumed directly by `RWAToken` via `IProofOfReserveFeed`.

**Governance layer**
* `RWAGovernor` (OZ Governor) + `RWATimelock` (2-day delay) — Timelock owns treasury and admin roles across the protocol.
* Voting: 1-day delay, 1-week voting period, 4% quorum, and zero proposal threshold in the current deployed testnet configuration. The project specification requests a 1% proposal threshold; this is listed as a known configuration gap unless the Governor threshold is updated before final submission.

**Factory layer**
* `AssetFactory` — Yul `create2` (production), Solidity `new {salt:}` (bench), EIP-1167 minimal proxy (bench).

**L2 Target:** Arbitrum Sepolia (primary). Deploy scripts L2-agnostic.

---

## Verified Arbitrum Sepolia Deployment

| Component | Address |
| :--- | :--- |
| GovernanceToken | `0x9542e2Db6caE43438f3D3e567131769F125eE3Cd` |
| Timelock | `0x2D5111a9aBd9e7532c6b61A29Ad9482F02639382` |
| Governor | `0x4DcB8f58cFacec4EfA27C3b25e4f4ffe83071E29` |
| PriceOracle | `0xae4d7803fB2CA431FdCF3A65CCD6Bdf9D1E343c7` |
| IssuerLicenseNFT | `0xCa12EAA7E0fe1FD09a301A10D16eE2BEB70231ba` |
| RWAToken Proxy | `0xa29c1467A2cb08DF721BDDec4D9aa312e42d80B5` |
| RWAToken Implementation | `0x5190154a9C1a353919B95a0a6cBBd0340464c30f` |
| AssetFactory | `0x214f8fc5a361BCAf5a051D3582e45c8c7BF97d86` |
| RWAmmPool | `0xDda8187E31Fb73112B650aF9261a956aFc822B51` |
| RWAVault | `0x7C45F21f68505D710fc2A32Ba4D27F5fb29540fA` |
| RewardDistributor | `0xa834147D52d77E65fE52bFE58d8db84Dc16E21d6` |
| PoRFeed Mock | `0x16Ff3c2E7952F6Fc0eD713969c7cC9954dbED708` |
| ETH/USD Mock | `0x74230F6Ca75652b2a13CADb06d45913fc3bAFdD4` |
| WETH Mock | `0xBD9Ee482640E70226569A317b2F7F21502FF0Aa9` |

---

## System Context Diagram

```mermaid
flowchart LR
    User[User / Liquidity Provider] --> Frontend[Frontend dApp]
    Issuer[Authorized Issuer] --> Frontend
    Frontend --> Contracts[RWA Protocol Contracts]
    Contracts --> Arbitrum[Arbitrum Sepolia]
    Contracts --> Feeds[Mock PoR and ETH/USD Feeds]
    Contracts --> Subgraph[The Graph Subgraph]
```

## Component Diagram

```mermaid
flowchart TD
    GovToken[GovernanceToken] --> Governor[RWAGovernor]
    Governor --> Timelock[RWATimelock]

    License[IssuerLicenseNFT] --> RWA[RWAToken Proxy]
    PoR[PoRFeed Mock] --> RWA
    RWA --> Vault[RWAVault]
    RWA --> Pool[RWAmmPool]

    WETH[Mock WETH] --> Pool
    ETHUSD[ETH/USD Mock] --> Oracle[PriceOracle]
    Oracle --> Pool

    Factory[AssetFactory] --> RWAImpl[RWAToken Implementation]
```

---

## Critical Flows

### Minting

```mermaid
sequenceDiagram
    participant Issuer
    participant License as IssuerLicenseNFT
    participant PoR as PoR Feed
    participant Token as RWAToken

    Issuer->>Token: mint(to, amount)
    Token->>License: check active issuer license
    Token->>PoR: read latest reserve amount
    Token->>Token: check reserve backing and staleness
    Token-->>Issuer: mint succeeds
```

### AMM Swap

```mermaid
sequenceDiagram
    participant User
    participant Pool as RWAmmPool
    participant TokenIn
    participant TokenOut

    User->>Pool: swap(amountIn, minOut)
    Pool->>Pool: calculate output with 0.3% fee
    Pool->>TokenIn: transferFrom user
    Pool->>TokenOut: transfer to user
    Pool->>Pool: verify k invariant
```

### Governance

```mermaid
sequenceDiagram
    participant User
    participant Governor
    participant Timelock
    participant Target

    User->>Governor: propose
    User->>Governor: vote
    Governor->>Timelock: queue
    Timelock->>Timelock: wait 2 days
    Governor->>Timelock: execute
    Timelock->>Target: call function
```

---

## Trust Assumptions

* The deployed testnet uses mock PoR, ETH/USD, and WETH contracts.
* The deployer key is used only for testnet demonstration.
* Production deployment should use a fresh multisig or DAO-controlled admin.
* Production feeds should be official Chainlink feeds where available.
* Users should verify contract addresses before interacting with the frontend.

---

## Architecture Decision Records (ADR)

* **ADR-01: Use Arbitrum Sepolia** — Chosen because the assignment requires L2 deployment and Arbitrum Sepolia is supported by Foundry and Arbiscan.
* **ADR-02: Use UUPS only for RWAToken** — RWAToken is the main asset contract and may require future upgrades. AMM, vault, and governance contracts are kept immutable to reduce complexity.
* **ADR-03: Use mock feeds for testnet** — Official production feeds are not always available on Arbitrum Sepolia, so mock Chainlink-style feeds were deployed for demonstration.
* **ADR-04: Use AMM instead of lending** — The project uses a custom constant-product AMM because it gives a clear DeFi primitive with measurable invariants.
* **ADR-05: Use ERC-4626 for the vault** — ERC-4626 standardizes deposit, withdrawal, and share accounting.

---

## Storage Layout — ERC-7201 Namespaced

Every upgradeable contract uses ERC-7201 namespaced storage. Each contract's state lives at a deterministic, isolated slot.

| Contract | Namespace | Slot |
| --- | --- | --- |
| `RWAToken` | `rwa.storage.RWAToken` | `0xdd85cfa97c47f2acd92b46e01ba9388114bdcd87e061e122e0eaa173d1c01000` |
| `RWATokenV2` | `rwa.storage.RWATokenV2` | `0x3a91f9769d062d6784eda99db897da7207a85c3e0e94fb4d51565839bb101600` |

**V1→V2 layout rules:**

* Append-only fields.
* No type changes.
* No struct reordering.
* Removed fields replaced with `__deprecated_X` placeholders.
* `forge inspect ... storage-layout` snapshots committed to `storage/`, diffed in CI.

---

## Five Design Patterns

1. **Factory + CREATE2** — `AssetFactory` for per-asset suite deployment, deterministic addresses across L2s.
2. **UUPS Proxy** — `RWAToken` upgradeable, `_authorizeUpgrade` Timelock-gated, V1→V2 path documented.
3. **Role-Based Access Control** — `AccessControl` everywhere; no `Ownable`, no `tx.origin`.
4. **Checks-Effects-Interactions + ReentrancyGuard** — AMM swap, vault paths, distributor drip.
5. **Pull-over-Push Payments** — `MerkleAirdrop.claim` (claimants pull) — bonus 6th counted as defensive depth.

---

## Decisions Locked

* **DeFi primitive:** AMM (not Lending Pool).
* **Upgradeable scope:** Only `RWAToken` (vault, AMM, governor immutable).
* **L2 target:** Arbitrum Sepolia.
* **Governance distribution:** Merkle airdrop, 6-month sweep deadline.
* **Yul target:** `AssetFactory.deployYul` + `computeAddressYul`.
* **Pair selection:** RWAToken/WETH canonical, mock USDC (6-dec) and mock ERC-20 (18-dec) in tests only.
* **AMM math:** Raw token units, no decimal normalization.
* **Vault asset:** `RWAToken`; yield via `RewardDistributor` (Synthetix-style streaming).
* **Inflation defense:** `_decimalsOffset() = 6`.
* **Oracle:** Per-feed configurable staleness (default 3600s), Arbitrum sequencer check (3600s grace), 18-decimal normalization.
* **Governor counting:** `GovernorCountingSimple`.
* **Airdrop:** Root immutable, governance powers limited to pause + post-deadline sweep.
* **Yul benchmark:** 3-way (Yul / Solidity-new / EIP-1167).
* **Fork tests:** Split mainnet (Uniswap V2, Chainlink ETH/USD) + Arbitrum (sequencer, USDC), env-gated.
* **Invariants pinned:** K-monotonic, LP supply conservation, vault rounding directions, inflation resistance, total supply conservation, treasury accounting.